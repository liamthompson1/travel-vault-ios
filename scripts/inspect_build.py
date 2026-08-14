#!/usr/bin/env python3
"""Inspect and manage a guarded App Store Connect release."""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from typing import Any

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature


API_ROOT = "https://api.appstoreconnect.apple.com/v1"
RETRYABLE_HTTP_STATUS = {429, 500, 502, 503, 504}
DEFAULT_RETRY_DELAYS = (1.0, 2.0)


class AppStoreConnectError(RuntimeError):
    pass


class AppStoreConnectVerificationError(AppStoreConnectError):
    """The final App Store readback has not reached the expected state yet."""


SEMANTIC_VERSION = re.compile(r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")
APP_STORE_VERSION = re.compile(
    r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\.(0|[1-9][0-9]*))?$"
)
LIVE_VERSION_STATES = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION"}
SUBMITTED_REVIEW_STATES = {
    "WAITING_FOR_REVIEW",
    "IN_REVIEW",
    "COMPLETING",
    "COMPLETE",
}
SUBMITTED_VERSION_STATES = {
    "WAITING_FOR_REVIEW",
    "IN_REVIEW",
    "ACCEPTED",
    "WAITING_FOR_EXPORT_COMPLIANCE",
    "PENDING_APPLE_RELEASE",
    "PENDING_DEVELOPER_RELEASE",
    "PROCESSING_FOR_DISTRIBUTION",
    "READY_FOR_DISTRIBUTION",
}


def parse_version(value: str) -> tuple[int, int, int]:
    match = SEMANTIC_VERSION.fullmatch(value)
    if not match:
        raise AppStoreConnectError(
            f"Version {value!r} is invalid; expected semantic version X.Y.Z"
        )
    return tuple(int(part) for part in match.groups())


def parse_app_store_version(value: str) -> tuple[int, int, int]:
    match = APP_STORE_VERSION.fullmatch(value)
    if not match:
        raise AppStoreConnectError(
            f"Live App Store version {value!r} is not a supported numeric version"
        )
    major, minor, patch = match.groups()
    return int(major), int(minor), int(patch or 0)


def validate_candidate_version(
    live_version: str | None, candidate_version: str, allow_version_jump: bool = False
) -> dict[str, Any]:
    candidate = parse_version(candidate_version)
    if live_version is None:
        if not allow_version_jump:
            raise AppStoreConnectError(
                "No live App Store version could be identified; explicit version override is required"
            )
        return {
            "liveVersion": None,
            "candidateVersion": candidate_version,
            "expectedVersion": None,
            "status": "override-approved",
            "reason": "no-live-version",
        }

    live = parse_app_store_version(live_version)
    expected = {
        "next-patch": (live[0], live[1], live[2] + 1),
        "next-minor": (live[0], live[1] + 1, 0),
        "next-major": (live[0] + 1, 0, 0),
    }
    expected_versions = {
        reason: ".".join(str(part) for part in version)
        for reason, version in expected.items()
    }
    if candidate <= live:
        raise AppStoreConnectError(
            f"Candidate version {candidate_version} must be newer than live version {live_version}"
        )
    for reason, version in expected.items():
        if candidate == version:
            return {
                "liveVersion": live_version,
                "candidateVersion": candidate_version,
                "expectedVersion": expected_versions["next-patch"],
                "expectedVersions": list(expected_versions.values()),
                "status": f"valid-{reason}",
                "reason": reason,
            }
    if not allow_version_jump:
        raise AppStoreConnectError(
            f"Candidate version {candidate_version} skips the allowed next versions "
            f"{', '.join(expected_versions.values())} after live version {live_version}; "
            "rerun with explicit "
            "version-jump approval if this is intentional"
        )
    return {
        "liveVersion": live_version,
        "candidateVersion": candidate_version,
        "expectedVersion": expected_versions["next-patch"],
        "expectedVersions": list(expected_versions.values()),
        "status": "override-approved",
        "reason": "intentional-version-jump",
    }


def b64url(value: bytes) -> str:
    return base64.urlsafe_b64encode(value).rstrip(b"=").decode("ascii")


def create_token(
    key_id: str,
    private_key_pem: str,
    issuer_id: str | None = None,
    now: int | None = None,
) -> str:
    issued_at = int(time.time() if now is None else now)
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload: dict[str, Any] = {
        "iat": issued_at,
        "exp": issued_at + 1200,
        "aud": "appstoreconnect-v1",
    }
    if issuer_id:
        payload["iss"] = issuer_id
    else:
        payload["sub"] = "user"
    encoded_header = b64url(json.dumps(header, separators=(",", ":")).encode())
    encoded_payload = b64url(json.dumps(payload, separators=(",", ":")).encode())
    signing_input = f"{encoded_header}.{encoded_payload}".encode("ascii")

    private_key = serialization.load_pem_private_key(private_key_pem.encode(), password=None)
    if not isinstance(private_key, ec.EllipticCurvePrivateKey):
        raise ValueError("APP_STORE_CONNECT_PRIVATE_KEY is not an EC private key")
    der_signature = private_key.sign(signing_input, ec.ECDSA(hashes.SHA256()))
    r, s = decode_dss_signature(der_signature)
    raw_signature = r.to_bytes(32, "big") + s.to_bytes(32, "big")
    return f"{encoded_header}.{encoded_payload}.{b64url(raw_signature)}"


@dataclass
class Client:
    token: str
    retry_delays: tuple[float, ...] = DEFAULT_RETRY_DELAYS

    @staticmethod
    def _http_error_message(error: urllib.error.HTTPError) -> str:
        try:
            body = error.read().decode("utf-8", errors="replace")
        finally:
            error.close()
        try:
            details = json.loads(body).get("errors", [])
            return "; ".join(
                f"{item.get('code', 'UNKNOWN')}: {item.get('detail') or item.get('title', '')}"
                for item in details
            )
        except json.JSONDecodeError:
            return body[:500]

    def _retry_delay(
        self, attempt: int, error: urllib.error.HTTPError | None = None
    ) -> float:
        if error is not None:
            retry_after = error.headers.get("Retry-After") if error.headers else None
            if retry_after:
                try:
                    return min(float(retry_after), 30.0)
                except ValueError:
                    pass
        return self.retry_delays[min(attempt, len(self.retry_delays) - 1)]

    def request(
        self,
        method: str,
        path: str,
        params: dict[str, Any] | None = None,
        body: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        query = urllib.parse.urlencode(params or {}, doseq=True)
        url = f"{API_ROOT}{path}" + (f"?{query}" if query else "")
        encoded_body = None if body is None else json.dumps(body).encode("utf-8")
        attempts = len(self.retry_delays) + 1
        for attempt in range(attempts):
            request = urllib.request.Request(
                url,
                data=encoded_body,
                method=method,
                headers={
                    "Authorization": f"Bearer {self.token}",
                    "Accept": "application/json",
                    "Content-Type": "application/json",
                },
            )
            try:
                with urllib.request.urlopen(request, timeout=30) as response:
                    return {} if response.status == 204 else json.load(response)
            except urllib.error.HTTPError as error:
                message = self._http_error_message(error)
                retryable = error.code in RETRYABLE_HTTP_STATUS
                if retryable and attempt < attempts - 1:
                    time.sleep(self._retry_delay(attempt, error))
                    continue
                suffix = f" after {attempts} attempts" if retryable else ""
                raise AppStoreConnectError(
                    f"App Store Connect returned HTTP {error.code}{suffix}: {message}"
                ) from error
            except (urllib.error.URLError, TimeoutError) as error:
                if attempt < attempts - 1:
                    time.sleep(self._retry_delay(attempt))
                    continue
                reason = getattr(error, "reason", error)
                raise AppStoreConnectError(
                    f"App Store Connect request failed after {attempts} attempts: {reason}"
                ) from error

        raise AssertionError("unreachable")

    def get(self, path: str, params: dict[str, Any] | None = None) -> dict[str, Any]:
        return self.request("GET", path, params=params)

    def attach_build(self, version_id: str, build_id: str) -> None:
        self.request(
            "PATCH",
            f"/appStoreVersions/{version_id}/relationships/build",
            body={"data": {"type": "builds", "id": build_id}},
        )

    def delete_app_store_version(self, version_id: str) -> None:
        self.request("DELETE", f"/appStoreVersions/{version_id}")

    def create_app_store_version(self, app_id: str, version: str) -> dict[str, Any]:
        return self.request(
            "POST",
            "/appStoreVersions",
            body={
                "data": {
                    "type": "appStoreVersions",
                    "attributes": {
                        "platform": "IOS",
                        "versionString": version,
                        "releaseType": "MANUAL",
                    },
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": app_id}}
                    },
                }
            },
        )["data"]

    def create_version_localization(
        self, version_id: str, locale: str, whats_new: str
    ) -> dict[str, Any]:
        return self.request(
            "POST",
            "/appStoreVersionLocalizations",
            body={
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "attributes": {"locale": locale, "whatsNew": whats_new},
                    "relationships": {
                        "appStoreVersion": {
                            "data": {"type": "appStoreVersions", "id": version_id}
                        }
                    },
                }
            },
        )["data"]

    def update_version_localization(
        self, localization_id: str, whats_new: str
    ) -> dict[str, Any]:
        return self.request(
            "PATCH",
            f"/appStoreVersionLocalizations/{localization_id}",
            body={
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "id": localization_id,
                    "attributes": {"whatsNew": whats_new},
                }
            },
        )["data"]

    def create_review_submission(self, app_id: str) -> dict[str, Any]:
        return self.request(
            "POST",
            "/reviewSubmissions",
            body={
                "data": {
                    "type": "reviewSubmissions",
                    "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                }
            },
        )["data"]

    def create_review_submission_item(
        self, submission_id: str, version_id: str
    ) -> dict[str, Any]:
        return self.request(
            "POST",
            "/reviewSubmissionItems",
            body={
                "data": {
                    "type": "reviewSubmissionItems",
                    "relationships": {
                        "reviewSubmission": {
                            "data": {"type": "reviewSubmissions", "id": submission_id}
                        },
                        "appStoreVersion": {
                            "data": {"type": "appStoreVersions", "id": version_id}
                        },
                    },
                }
            },
        )["data"]

    def submit_review_submission(self, submission_id: str) -> dict[str, Any]:
        return self.request(
            "PATCH",
            f"/reviewSubmissions/{submission_id}",
            body={
                "data": {
                    "type": "reviewSubmissions",
                    "id": submission_id,
                    "attributes": {"submitted": True},
                }
            },
        )["data"]


def select_build(builds: list[dict[str, Any]], build_number: str | None) -> dict[str, Any]:
    if build_number:
        matches = [item for item in builds if item.get("attributes", {}).get("version") == build_number]
        if len(matches) != 1:
            raise AppStoreConnectError(
                f"Expected one eligible build numbered {build_number}, found {len(matches)}"
            )
        return matches[0]
    if not builds:
        raise AppStoreConnectError("No processed App Store-eligible build was found")
    return max(builds, key=lambda item: item.get("attributes", {}).get("uploadedDate", ""))


def get_live_version(client: Client, app_id: str) -> str | None:
    versions = client.get(
        f"/apps/{app_id}/appStoreVersions",
        {
            "filter[platform]": "IOS",
            "fields[appStoreVersions]": "versionString,appVersionState,appStoreState,createdDate",
            "limit": 200,
        },
    ).get("data", [])
    live_versions = []
    for item in versions:
        attributes = item.get("attributes", {})
        states = {attributes.get("appVersionState"), attributes.get("appStoreState")}
        if states & LIVE_VERSION_STATES:
            live_versions.append(attributes.get("versionString"))
    parsed = [(parse_app_store_version(value), value) for value in live_versions if value]
    return max(parsed)[1] if parsed else None


def validate_version(
    client: Client, app_id: str, version: str, allow_version_jump: bool = False
) -> dict[str, Any]:
    return validate_candidate_version(
        get_live_version(client, app_id), version, allow_version_jump
    )


def inspect(client: Client, app_id: str, version: str, build_number: str | None) -> dict[str, Any]:
    app = client.get(
        f"/apps/{app_id}", {"fields[apps]": "name,bundleId,primaryLocale"}
    )["data"]
    builds = client.get(
        "/builds",
        {
            "filter[app]": app_id,
            "filter[preReleaseVersion.version]": version,
            "filter[preReleaseVersion.platform]": "IOS",
            "filter[processingState]": "VALID",
            "filter[buildAudienceType]": "APP_STORE_ELIGIBLE",
            "fields[builds]": "version,uploadedDate,processingState,buildAudienceType,expired",
            "sort": "-uploadedDate",
            "limit": 20,
        },
    ).get("data", [])
    if not builds:
        version_builds = client.get(
            "/builds",
            {
                "filter[app]": app_id,
                "filter[preReleaseVersion.version]": version,
                "filter[preReleaseVersion.platform]": "IOS",
                "fields[builds]": "version,uploadedDate,processingState,buildAudienceType,expired",
                "sort": "-uploadedDate",
                "limit": 20,
            },
        ).get("data", [])
        recent_builds = []
        marketing_versions: dict[str, str] = {}
        if not version_builds:
            recent_response = client.get(
                "/builds",
                {
                    "filter[app]": app_id,
                    "fields[builds]": "version,uploadedDate,processingState,buildAudienceType,expired,preReleaseVersion",
                    "include": "preReleaseVersion",
                    "fields[preReleaseVersions]": "version,platform",
                    "sort": "-uploadedDate",
                    "limit": 10,
                },
            )
            recent_builds = recent_response.get("data", [])
            marketing_versions = {
                item["id"]: item.get("attributes", {}).get("version", "unknown")
                for item in recent_response.get("included", [])
                if item.get("type") == "preReleaseVersions"
            }
        diagnostic = version_builds or recent_builds
        summary = []
        for item in diagnostic:
            details = {"id": item["id"], **item.get("attributes", {})}
            prerelease_id = (
                item.get("relationships", {}).get("preReleaseVersion", {}).get("data") or {}
            ).get("id")
            if prerelease_id in marketing_versions:
                details["marketingVersion"] = marketing_versions[prerelease_id]
            summary.append(details)
        scope = f"version {version}" if version_builds else "the app's recent builds"
        raise AppStoreConnectError(
            "No processed App Store-eligible build was found for "
            f"version {version}. Apple returned these builds for {scope}: "
            f"{json.dumps(summary, sort_keys=True)}"
        )
    build = select_build(builds, build_number)
    versions = client.get(
        f"/apps/{app_id}/appStoreVersions",
        {
            "filter[platform]": "IOS",
            "filter[versionString]": version,
            "fields[appStoreVersions]": "versionString,appVersionState,releaseType,build",
            "include": "build",
            "limit": 5,
        },
    ).get("data", [])

    version_record = versions[0] if len(versions) == 1 else None
    attached_build_id = None
    if version_record:
        attached_build_id = (
            version_record.get("relationships", {}).get("build", {}).get("data") or {}
        ).get("id")

    return {
        "app": {
            "id": app["id"],
            "name": app.get("attributes", {}).get("name"),
            "bundleId": app.get("attributes", {}).get("bundleId"),
            "primaryLocale": app.get("attributes", {}).get("primaryLocale"),
        },
        "requestedVersion": version,
        "selectedBuild": {
            "id": build["id"],
            **build.get("attributes", {}),
        },
        "appStoreVersion": None
        if version_record is None
        else {
            "id": version_record["id"],
            **version_record.get("attributes", {}),
            "attachedBuildId": attached_build_id,
        },
        "readiness": {
            "processedBuildFound": True,
            "appStoreVersionExists": version_record is not None,
            "selectedBuildAlreadyAttached": attached_build_id == build["id"],
        },
        "mode": "inspect-only",
    }


def ensure_version(
    client: Client,
    app_id: str,
    version: str,
    build_number: str | None,
    allow_version_jump: bool = False,
) -> dict[str, Any]:
    version_validation = validate_version(client, app_id, version, allow_version_jump)
    result = inspect(client, app_id, version, build_number)
    created = result["appStoreVersion"] is None
    if created:
        version_record = client.create_app_store_version(app_id, version)
        result["appStoreVersion"] = {
            "id": version_record["id"],
            **version_record.get("attributes", {}),
            "attachedBuildId": None,
        }
        result["readiness"]["appStoreVersionExists"] = True
        result["readiness"]["selectedBuildAlreadyAttached"] = False

    result["mode"] = "ensure-version"
    result["actions"] = {
        "versionCreated": created,
        "releaseType": result["appStoreVersion"].get("releaseType", "MANUAL"),
        "versionValidation": version_validation,
    }
    return result


def update_whats_new(
    client: Client,
    version_id: str,
    locale: str,
    whats_new: str,
    localized_whats_new: dict[str, str] | None = None,
) -> dict[str, Any]:
    localizations = client.get(
        f"/appStoreVersions/{version_id}/appStoreVersionLocalizations",
        {"fields[appStoreVersionLocalizations]": "locale,whatsNew", "limit": 50},
    ).get("data", [])
    desired = {locale: whats_new}
    desired.update(localized_whats_new or {})
    existing_by_locale: dict[str, list[dict[str, Any]]] = {}
    for localization in localizations:
        localization_locale = localization.get("attributes", {}).get("locale")
        if localization_locale:
            existing_by_locale.setdefault(localization_locale, []).append(localization)

    for desired_locale in desired:
        matches = existing_by_locale.get(desired_locale, [])
        if len(matches) > 1:
            raise AppStoreConnectError(
                f"Found multiple App Store localizations for locale {desired_locale}"
            )

    results = []
    created_locales = []
    for desired_locale, desired_text in desired.items():
        text = desired_text.strip()
        if not text:
            raise AppStoreConnectError(
                f"What's New text for locale {desired_locale} must not be empty"
            )
        matches = existing_by_locale.get(desired_locale, [])
        if matches:
            localization = matches[0]
        else:
            created = client.create_version_localization(version_id, desired_locale, text)
            localization = {
                "id": created["id"],
                "attributes": {"locale": desired_locale, "whatsNew": text},
            }
            created_locales.append(desired_locale)
        changed = localization.get("attributes", {}).get("whatsNew") != text
        if changed:
            client.update_version_localization(localization["id"], text)
        results.append(
            {
                "id": localization["id"],
                "locale": desired_locale,
                "changed": changed,
            }
        )
    return {
        "localizations": results,
        "changed": any(item["changed"] for item in results),
        "created": bool(created_locales),
        "createdLocales": created_locales,
        "preservedLocales": sorted(set(existing_by_locale) - set(desired)),
    }


def find_draft_submission(client: Client, app_id: str, version_id: str) -> dict[str, Any] | None:
    submissions = client.get(
        f"/apps/{app_id}/reviewSubmissions",
        {
            "filter[platform]": "IOS",
            "filter[state]": "READY_FOR_REVIEW",
            "fields[reviewSubmissions]": "platform,state,items",
            "limit": 20,
        },
    ).get("data", [])
    reusable = None
    for submission in submissions:
        items = client.get(
            f"/reviewSubmissions/{submission['id']}/items",
            {"fields[reviewSubmissionItems]": "state,appStoreVersion", "limit": 50},
        ).get("data", [])
        for item in items:
            related_version = (
                item.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}
            ).get("id")
            if related_version == version_id:
                return {"submission": submission, "item": item}
        if reusable is None and not items:
            reusable = {"submission": submission, "item": None}
    return reusable


def verify_review_state(
    client: Client,
    app_id: str,
    version_id: str,
    version: str,
    build_id: str,
    expected_localizations: dict[str, str],
    expected_submission_states: set[str],
    expected_version_states: set[str],
    submitted_for_review: bool,
) -> dict[str, Any]:
    version_record = client.get(
        f"/appStoreVersions/{version_id}",
        {
            "fields[appStoreVersions]": "versionString,appVersionState,build",
            "include": "build",
        },
    )["data"]
    attributes = version_record.get("attributes", {})
    attached_build_id = (
        version_record.get("relationships", {}).get("build", {}).get("data") or {}
    ).get("id")
    problems = []
    if attributes.get("versionString") != version:
        problems.append(
            f"version is {attributes.get('versionString')!r}, expected {version!r}"
        )
    if attached_build_id != build_id:
        problems.append(
            f"attached build is {attached_build_id!r}, expected {build_id!r}"
        )
    version_state = attributes.get("appVersionState")
    if version_state not in expected_version_states:
        problems.append(
            f"version state is {version_state!r}, expected one of "
            f"{sorted(expected_version_states)}"
        )

    localizations = client.get(
        f"/appStoreVersions/{version_id}/appStoreVersionLocalizations",
        {"fields[appStoreVersionLocalizations]": "locale,whatsNew", "limit": 50},
    ).get("data", [])
    actual_notes = {
        item.get("attributes", {}).get("locale"): item.get("attributes", {}).get("whatsNew")
        for item in localizations
    }
    for expected_locale, expected_text in expected_localizations.items():
        if actual_notes.get(expected_locale) != expected_text:
            problems.append(f"What's New for {expected_locale} does not match the release notes")

    review = find_review_submission_item(client, app_id, version_id)
    submission_state = None
    if review is None:
        problems.append("the version is not attached to a review submission")
    else:
        submission_state = review["submission"].get("attributes", {}).get("state")
        if submission_state not in expected_submission_states:
            problems.append(
                f"review submission state is {submission_state!r}, expected one of "
                f"{sorted(expected_submission_states)}"
            )

    if problems:
        raise AppStoreConnectVerificationError(
            "Final App Store verification failed: " + "; ".join(problems)
        )
    return {
        "versionId": version_id,
        "versionState": version_state,
        "attachedBuildId": attached_build_id,
        "verifiedLocales": sorted(expected_localizations),
        "submissionId": review["submission"]["id"],
        "submissionItemId": review["item"]["id"],
        "submissionState": submission_state,
        "submittedForReview": submitted_for_review,
    }


def verify_ready_for_review(
    client: Client,
    app_id: str,
    version_id: str,
    version: str,
    build_id: str,
    expected_localizations: dict[str, str],
) -> dict[str, Any]:
    return verify_review_state(
        client,
        app_id,
        version_id,
        version,
        build_id,
        expected_localizations,
        {"READY_FOR_REVIEW"},
        {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW"},
        False,
    )


def verify_submitted_for_review(
    client: Client,
    app_id: str,
    version_id: str,
    version: str,
    build_id: str,
    expected_localizations: dict[str, str],
) -> dict[str, Any]:
    return verify_review_state(
        client,
        app_id,
        version_id,
        version,
        build_id,
        expected_localizations,
        SUBMITTED_REVIEW_STATES,
        SUBMITTED_VERSION_STATES,
        True,
    )


def find_review_submission_item(
    client: Client, app_id: str, version_id: str
) -> dict[str, Any] | None:
    submissions = client.get(
        f"/apps/{app_id}/reviewSubmissions",
        {"fields[reviewSubmissions]": "platform,state,items", "limit": 200},
    ).get("data", [])
    for submission in submissions:
        items = client.get(
            f"/reviewSubmissions/{submission['id']}/items",
            {"fields[reviewSubmissionItems]": "state,appStoreVersion", "limit": 200},
        ).get("data", [])
        for item in items:
            related_version = (
                item.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}
            ).get("id")
            if related_version == version_id:
                return {"submission": submission, "item": item}
    return None


def delete_test_version(
    client: Client, app_id: str, version: str, expected_version_id: str
) -> dict[str, Any]:
    versions = client.get(
        f"/apps/{app_id}/appStoreVersions",
        {
            "filter[platform]": "IOS",
            "filter[versionString]": version,
            "fields[appStoreVersions]": "versionString,appVersionState,appStoreState,build",
            "include": "build",
            "limit": 5,
        },
    ).get("data", [])
    if len(versions) != 1:
        raise AppStoreConnectError(
            f"Expected exactly one App Store version {version}, found {len(versions)}"
        )

    version_record = versions[0]
    if version_record["id"] != expected_version_id:
        raise AppStoreConnectError(
            f"Version record ID mismatch: expected {expected_version_id}, found {version_record['id']}"
        )
    state = version_record.get("attributes", {}).get("appVersionState")
    if state != "PREPARE_FOR_SUBMISSION":
        raise AppStoreConnectError(
            f"Version {version} is in state {state}; only PREPARE_FOR_SUBMISSION may be deleted"
        )
    attached_build = (
        version_record.get("relationships", {}).get("build", {}).get("data") or {}
    ).get("id")
    if attached_build:
        raise AppStoreConnectError(
            f"Version {version} has attached build {attached_build}; refusing to delete it"
        )
    review_item = find_review_submission_item(client, app_id, version_record["id"])
    if review_item:
        raise AppStoreConnectError(
            f"Version {version} belongs to review submission "
            f"{review_item['submission']['id']}; refusing to delete it"
        )

    client.delete_app_store_version(version_record["id"])
    return {
        "mode": "delete-test-version",
        "deleted": {
            "type": "appStoreVersions",
            "id": version_record["id"],
            "versionString": version,
            "previousState": state,
        },
        "preserved": {
            "appId": app_id,
            "attachedBuildId": None,
            "reviewSubmissionId": None,
        },
    }


def prepare_ready_for_review(
    client: Client,
    app_id: str,
    version: str,
    build_number: str | None,
    whats_new: str,
    allow_version_jump: bool = False,
    localized_whats_new: dict[str, str] | None = None,
) -> dict[str, Any]:
    if not whats_new.strip():
        raise AppStoreConnectError("What's New text must not be empty")

    result = ensure_version(
        client, app_id, version, build_number, allow_version_jump
    )
    version_record = result["appStoreVersion"]

    allowed_states = {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW"}
    state = version_record.get("appVersionState")
    if state not in allowed_states:
        raise AppStoreConnectError(
            f"App Store version {version} is in state {state}; refusing to modify it"
        )

    locale = result["app"].get("primaryLocale")
    if not locale:
        raise AppStoreConnectError("The app has no primary locale; refusing to update What's New")
    localization = update_whats_new(
        client,
        version_record["id"],
        locale,
        whats_new.strip(),
        localized_whats_new,
    )

    build = result["selectedBuild"]
    attached = version_record.get("attachedBuildId") == build["id"]
    if not attached:
        client.attach_build(version_record["id"], build["id"])
        version_record["attachedBuildId"] = build["id"]
        result["readiness"]["selectedBuildAlreadyAttached"] = True

    existing = find_draft_submission(client, app_id, version_record["id"])
    submission_created = False
    item_created = False
    if existing and existing["item"]:
        submission = existing["submission"]
        item = existing["item"]
    else:
        if existing:
            submission = existing["submission"]
        else:
            submission = client.create_review_submission(app_id)
            submission_created = True
        item = client.create_review_submission_item(submission["id"], version_record["id"])
        item_created = True

    submission_state = submission.get("attributes", {}).get(
        "state", "READY_FOR_REVIEW"
    )
    version_record["appVersionState"] = submission_state

    result["mode"] = "prepare-ready-for-review"
    result["actions"].update({
        "buildAttached": not attached,
        "whatsNewLocalizations": localization["localizations"],
        "whatsNewChanged": localization["changed"],
        "whatsNewLocalizationCreated": localization["created"],
        "whatsNewCreatedLocales": localization["createdLocales"],
        "whatsNewPreservedLocales": localization["preservedLocales"],
        "draftSubmissionCreated": submission_created,
        "draftSubmissionItemCreated": item_created,
        "submissionId": submission["id"],
        "submissionState": submission_state,
        "submissionItemId": item["id"],
        "submittedForReview": False,
    })
    expected_localizations = {locale: whats_new.strip()}
    expected_localizations.update(localized_whats_new or {})
    verification = verify_ready_for_review(
        client,
        app_id,
        version_record["id"],
        version,
        build["id"],
        expected_localizations,
    )
    result["verification"] = verification
    result["appStoreVersion"]["appVersionState"] = verification["versionState"]
    return result


def submit_for_review(
    client: Client,
    app_id: str,
    version: str,
    build_number: str | None,
    whats_new: str,
    allow_version_jump: bool = False,
    localized_whats_new: dict[str, str] | None = None,
) -> dict[str, Any]:
    if not whats_new.strip():
        raise AppStoreConnectError("What's New text must not be empty")

    inspected = ensure_version(
        client, app_id, version, build_number, allow_version_jump
    )
    version_record = inspected["appStoreVersion"]
    build = inspected["selectedBuild"]
    locale = inspected["app"].get("primaryLocale")
    if not locale:
        raise AppStoreConnectError("The app has no primary locale; refusing to submit it")
    expected_localizations = {locale: whats_new.strip()}
    expected_localizations.update(localized_whats_new or {})
    existing = find_review_submission_item(client, app_id, version_record["id"])
    existing_state = (
        existing["submission"].get("attributes", {}).get("state")
        if existing
        else None
    )
    if existing_state in SUBMITTED_REVIEW_STATES:
        verification = verify_submitted_for_review(
            client,
            app_id,
            version_record["id"],
            version,
            build["id"],
            expected_localizations,
        )
        inspected["mode"] = "submit-for-review"
        inspected["verification"] = verification
        inspected["actions"].update(
            {
                "alreadySubmitted": True,
                "submissionId": verification["submissionId"],
                "submissionState": verification["submissionState"],
                "submittedForReview": True,
            }
        )
        inspected["appStoreVersion"]["appVersionState"] = verification["versionState"]
        return inspected
    if existing_state in {"UNRESOLVED_ISSUES", "CANCELING"}:
        raise AppStoreConnectError(
            f"Review submission {existing['submission']['id']} is in state "
            f"{existing_state}; it needs manual attention"
        )

    result = prepare_ready_for_review(
        client,
        app_id,
        version,
        build_number,
        whats_new,
        allow_version_jump,
        localized_whats_new,
    )
    submission_id = result["actions"]["submissionId"]
    client.submit_review_submission(submission_id)
    verification = verify_submitted_for_review(
        client,
        app_id,
        result["appStoreVersion"]["id"],
        version,
        result["selectedBuild"]["id"],
        expected_localizations,
    )
    result["mode"] = "submit-for-review"
    result["verification"] = verification
    result["actions"].update(
        {
            "alreadySubmitted": False,
            "submissionState": verification["submissionState"],
            "submittedForReview": True,
        }
    )
    result["appStoreVersion"]["appVersionState"] = verification["versionState"]
    return result


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", required=True, help="Marketing version, for example 5.0.1")
    parser.add_argument("--build-number", help="Optional exact build number; defaults to newest eligible build")
    parser.add_argument(
        "--delete-test-version",
        action="store_true",
        help="Delete one guarded test version record only",
    )
    parser.add_argument(
        "--expected-version-id",
        help="Exact App Store version record ID required for guarded deletion",
    )
    parser.add_argument(
        "--validate-version",
        action="store_true",
        help="Compare the candidate with the live App Store version without changing state",
    )
    parser.add_argument(
        "--allow-version-jump",
        action="store_true",
        help="Approve an intentional version above the next patch version",
    )
    parser.add_argument(
        "--ensure-version",
        action="store_true",
        help="Create the App Store version with manual release if it does not already exist",
    )
    parser.add_argument(
        "--prepare-ready-for-review",
        action="store_true",
        help="Attach the build and add the version to a draft submission",
    )
    parser.add_argument(
        "--submit-for-review",
        action="store_true",
        help="Prepare the version and submit it to Apple Review",
    )
    parser.add_argument(
        "--whats-new",
        help="Required release notes for the app's primary locale when preparing",
    )
    parser.add_argument(
        "--confirm",
        help="Must match the requested mutation",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    key_id = os.environ.get("APP_STORE_CONNECT_KEY_ID", "").strip()
    private_key = os.environ.get("APP_STORE_CONNECT_PRIVATE_KEY", "").strip()
    app_id = os.environ.get("APP_STORE_CONNECT_APP_ID", "").strip()
    issuer_id = os.environ.get("APP_STORE_CONNECT_ISSUER_ID", "").strip() or None
    missing = [
        name
        for name, value in (
            ("APP_STORE_CONNECT_KEY_ID", key_id),
            ("APP_STORE_CONNECT_PRIVATE_KEY", private_key),
            ("APP_STORE_CONNECT_APP_ID", app_id),
        )
        if not value
    ]
    if missing:
        print(f"Missing required configuration: {', '.join(missing)}", file=sys.stderr)
        return 2

    try:
        token = create_token(key_id, private_key, issuer_id=issuer_id)
        client = Client(token)
        operations = sum(
            bool(value)
            for value in (
                args.validate_version,
                args.ensure_version,
                args.prepare_ready_for_review,
                args.submit_for_review,
                args.delete_test_version,
            )
        )
        if operations > 1:
            raise AppStoreConnectError(
                "Choose only one mutation or validation operation"
            )
        if args.delete_test_version:
            expected_confirmation = f"DELETE_VERSION_{args.version}"
            if args.confirm != expected_confirmation:
                raise AppStoreConnectError(
                    f"Deletion requires --confirm {expected_confirmation}"
                )
            if not args.expected_version_id:
                raise AppStoreConnectError(
                    "Deletion requires the exact --expected-version-id"
                )
            result = delete_test_version(
                client, app_id, args.version, args.expected_version_id
            )
        elif args.submit_for_review:
            if args.confirm != "SUBMIT_FOR_REVIEW":
                raise AppStoreConnectError(
                    "Submission requires --confirm SUBMIT_FOR_REVIEW"
                )
            result = submit_for_review(
                client,
                app_id,
                args.version,
                args.build_number,
                args.whats_new or "",
                args.allow_version_jump,
            )
        elif args.prepare_ready_for_review:
            if args.confirm != "READY_FOR_REVIEW":
                raise AppStoreConnectError(
                    "Preparing requires --confirm READY_FOR_REVIEW"
                )
            result = prepare_ready_for_review(
                client,
                app_id,
                args.version,
                args.build_number,
                args.whats_new or "",
                args.allow_version_jump,
            )
        elif args.ensure_version:
            if args.confirm != "CREATE_VERSION":
                raise AppStoreConnectError(
                    "Ensuring a version requires --confirm CREATE_VERSION"
                )
            result = ensure_version(
                client, app_id, args.version, args.build_number, args.allow_version_jump
            )
        elif args.validate_version:
            result = {
                "mode": "validate-version",
                "versionValidation": validate_version(
                    client, app_id, args.version, args.allow_version_jump
                ),
            }
        else:
            result = inspect(client, app_id, args.version, args.build_number)
    except (AppStoreConnectError, ValueError) as error:
        print(str(error), file=sys.stderr)
        return 1

    print(json.dumps(result, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
