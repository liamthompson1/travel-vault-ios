#!/usr/bin/env python3
"""Inspect an App Store Connect build without changing App Store state."""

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


class AppStoreConnectError(RuntimeError):
    pass


SEMANTIC_VERSION = re.compile(r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")
APP_STORE_VERSION = re.compile(
    r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:\.(0|[1-9][0-9]*))?$"
)
LIVE_VERSION_STATES = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION"}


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
            body = error.read().decode("utf-8", errors="replace")
            try:
                details = json.loads(body).get("errors", [])
                message = "; ".join(
                    f"{item.get('code', 'UNKNOWN')}: {item.get('detail') or item.get('title', '')}"
                    for item in details
                )
            except json.JSONDecodeError:
                message = body[:500]
            raise AppStoreConnectError(f"App Store Connect returned HTTP {error.code}: {message}") from error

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
    matches = [item for item in localizations if item.get("attributes", {}).get("locale") == locale]
    if len(matches) > 1:
        raise AppStoreConnectError(
            f"Found multiple App Store localizations for primary locale {locale}"
        )
    if not matches:
        localization = client.create_version_localization(version_id, locale, whats_new)
        localizations.append(
            {"id": localization["id"], "attributes": {"locale": locale, "whatsNew": whats_new}}
        )

    translations = localized_whats_new or {}
    results = []
    for localization in localizations:
        localization_locale = localization.get("attributes", {}).get("locale")
        text = translations.get(localization_locale, whats_new).strip()
        if not text:
            raise AppStoreConnectError(
                f"What's New text for locale {localization_locale} must not be empty"
            )
        changed = localization.get("attributes", {}).get("whatsNew") != text
        if changed:
            client.update_version_localization(localization["id"], text)
        results.append(
            {
                "id": localization["id"],
                "locale": localization_locale,
                "changed": changed,
            }
        )
    return {
        "localizations": results,
        "changed": any(item["changed"] for item in results),
        "created": not matches,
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
    return None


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
    if existing:
        submission = existing["submission"]
        item = existing["item"]
        created = False
    else:
        submission = client.create_review_submission(app_id)
        item = client.create_review_submission_item(submission["id"], version_record["id"])
        created = True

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
        "draftSubmissionCreated": created,
        "submissionId": submission["id"],
        "submissionState": submission_state,
        "submissionItemId": item["id"],
        "submittedForReview": False,
    })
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
        help="Attach the build and add the version to a draft submission; never submit it",
    )
    parser.add_argument(
        "--whats-new",
        help="Required release notes for the app's primary locale when preparing",
    )
    parser.add_argument(
        "--confirm",
        help="Must be CREATE_VERSION or READY_FOR_REVIEW for the corresponding mutation",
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
        elif args.prepare_ready_for_review:
            if args.confirm != "READY_FOR_REVIEW":
                raise AppStoreConnectError(
                    "Preparing requires --confirm READY_FOR_REVIEW; submission is intentionally unsupported"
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
