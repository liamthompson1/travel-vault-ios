#!/usr/bin/env python3
"""Prepare the newest Xcode Cloud release candidate for review once it succeeds."""

from __future__ import annotations

import json
import os
import re
import sys
from datetime import datetime
from pathlib import Path

try:
    from .inspect_build import (
        AppStoreConnectError,
        AppStoreConnectVerificationError,
        Client,
        create_token,
        prepare_ready_for_review,
    )
except ImportError:
    from inspect_build import (
        AppStoreConnectError,
        AppStoreConnectVerificationError,
        Client,
        create_token,
        prepare_ready_for_review,
    )


BRANCH_PATTERN = re.compile(r"^release-candidate/v([0-9]+\.[0-9]+\.[0-9]+)$")
REQUIRED_LOCALES = {"en-US", "de-DE", "es-ES"}
MAX_WHATS_NEW_LENGTH = 4_000


def timestamp(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def newest_release_candidate(
    client: Client,
    app_id: str,
    run_id: str | None = None,
    source_commit: str | None = None,
) -> dict | None:
    products = client.get(
        "/ciProducts",
        {"filter[app]": app_id, "fields[ciProducts]": "name,productType", "limit": 20},
    ).get("data", [])
    if len(products) != 1:
        raise AppStoreConnectError(
            f"Expected one Xcode Cloud product for app {app_id}, found {len(products)}"
        )
    response = client.get(
        f"/ciProducts/{products[0]['id']}/buildRuns",
        {
            "sort": "-number",
            "fields[ciBuildRuns]": (
                "number,createdDate,finishedDate,sourceCommit,executionProgress,completionStatus,"
                "workflow,sourceBranchOrTag"
            ),
            "include": "workflow,sourceBranchOrTag",
            "fields[ciWorkflows]": "name,isEnabled",
            "fields[scmGitReferences]": "name,canonicalName,kind",
            "limit": 50,
        },
    )
    included = {item["id"]: item for item in response.get("included", [])}
    for run in response.get("data", []):
        if run_id and run["id"] != run_id:
            continue
        attributes = run.get("attributes", {})
        commit = (attributes.get("sourceCommit") or {}).get("commitSha")
        if source_commit and commit != source_commit:
            continue
        workflow_id = (
            run.get("relationships", {}).get("workflow", {}).get("data") or {}
        ).get("id")
        branch_id = (
            run.get("relationships", {}).get("sourceBranchOrTag", {}).get("data") or {}
        ).get("id")
        workflow = included.get(workflow_id, {}).get("attributes", {})
        branch = included.get(branch_id, {}).get("attributes", {})
        match = BRANCH_PATTERN.fullmatch(branch.get("name", ""))
        if workflow.get("name") == "Release Candidate" and match:
            return {
                "id": run["id"],
                "number": attributes.get("number"),
                "createdDate": attributes.get("createdDate"),
                "executionProgress": attributes.get("executionProgress"),
                "completionStatus": attributes.get("completionStatus"),
                "sourceCommit": commit,
                "version": match.group(1),
                "branch": branch.get("name"),
            }
    if run_id or source_commit:
        return None
    raise AppStoreConnectError("No Xcode Cloud Release Candidate run was found")


def find_processed_build(
    client: Client,
    app_id: str,
    run: dict,
    build_number: str | None = None,
) -> dict | None:
    builds = client.get(
        "/builds",
        {
            "filter[app]": app_id,
            "filter[preReleaseVersion.version]": run["version"],
            "filter[preReleaseVersion.platform]": "IOS",
            "filter[processingState]": "VALID",
            "filter[buildAudienceType]": "APP_STORE_ELIGIBLE",
            "fields[builds]": "version,uploadedDate,processingState,buildAudienceType,expired",
            "sort": "-uploadedDate",
            "limit": 20,
        },
    ).get("data", [])
    eligible = [
        item
        for item in builds
        if item.get("attributes", {}).get("uploadedDate")
        and timestamp(item["attributes"]["uploadedDate"]) >= timestamp(run["createdDate"])
        and (
            build_number is None
            or item.get("attributes", {}).get("version") == build_number
        )
    ]
    return eligible[0] if eligible else None


def load_release_notes(path_template: str, version: str) -> dict[str, str]:
    path = Path(path_template.format(version=version))
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise AppStoreConnectError(f"Unable to read release notes at {path}: {error}") from error
    if not isinstance(document, dict) or document.get("version") != version:
        raise AppStoreConnectError(
            f"Release notes at {path} do not declare expected version {version}"
        )
    localizations = document.get("localizations")
    if not isinstance(localizations, dict) or set(localizations) != REQUIRED_LOCALES:
        raise AppStoreConnectError(
            f"Release notes at {path} must contain exactly {sorted(REQUIRED_LOCALES)}"
        )
    values = {}
    for locale in sorted(REQUIRED_LOCALES):
        item = localizations[locale]
        text = item.get("whatsNew") if isinstance(item, dict) else None
        if not isinstance(text, str) or not text.strip():
            raise AppStoreConnectError(f"Release notes for {locale} must not be empty")
        if len(text) > MAX_WHATS_NEW_LENGTH:
            raise AppStoreConnectError(
                f"Release notes for {locale} exceed {MAX_WHATS_NEW_LENGTH} characters"
            )
        values[locale] = text.strip()
    return values


def automate(
    client: Client,
    app_id: str,
    whats_new: str,
    version_overrides: set[str],
    localized_whats_new: dict[str, str] | None = None,
    release_notes_path: str | None = None,
    xcode_cloud_run_id: str | None = None,
    expected_version: str | None = None,
    expected_branch: str | None = None,
    build_number: str | None = None,
    expected_commit: str | None = None,
) -> dict:
    run = newest_release_candidate(
        client, app_id, xcode_cloud_run_id, expected_commit
    )
    if run is None:
        return {
            "mode": "automatic-release-preparation",
            "status": "waiting-for-xcode-cloud-run",
            "expected": {
                "branch": expected_branch,
                "commit": expected_commit,
                "version": expected_version,
            },
        }
    if expected_version and run["version"] != expected_version:
        raise AppStoreConnectError(
            f"Xcode Cloud run {run['number']} is version {run['version']}, "
            f"not requested version {expected_version}"
        )
    if expected_branch and run["branch"] != expected_branch:
        raise AppStoreConnectError(
            f"Xcode Cloud run {run['number']} is from {run['branch']}, "
            f"not requested branch {expected_branch}"
        )
    if run["executionProgress"] != "COMPLETE":
        return {
            "mode": "automatic-release-preparation",
            "status": "waiting-for-xcode-cloud",
            "xcodeCloudRun": run,
        }
    if run["completionStatus"] != "SUCCEEDED":
        raise AppStoreConnectError(
            f"Newest Xcode Cloud Release Candidate run {run['number']} "
            f"finished with {run['completionStatus']}"
        )
    build = find_processed_build(
        client, app_id, run, build_number or str(run["number"])
    )
    if build is None:
        return {
            "mode": "automatic-release-preparation",
            "status": "waiting-for-processed-build",
            "xcodeCloudRun": run,
        }
    if release_notes_path:
        localized_whats_new = load_release_notes(release_notes_path, run["version"])
        whats_new = localized_whats_new["en-US"]
    result = prepare_ready_for_review(
        client,
        app_id,
        run["version"],
        build.get("attributes", {}).get("version"),
        whats_new,
        run["version"] in version_overrides,
        localized_whats_new,
    )
    result["automation"] = {
        "status": "ready-for-review",
        "xcodeCloudRun": run,
        "submittedForReview": False,
    }
    return result


def main() -> int:
    release_notes_path = os.environ.get("RELEASE_NOTES_PATH", "").strip() or None
    values = {
        name: os.environ.get(name, "").strip()
        for name in (
            "APP_STORE_CONNECT_APP_ID",
            "APP_STORE_CONNECT_KEY_ID",
            "APP_STORE_CONNECT_PRIVATE_KEY",
        )
    }
    missing = [name for name, value in values.items() if not value]
    whats_new = os.environ.get("APP_STORE_WHATS_NEW", "").strip()
    if not whats_new and not release_notes_path:
        missing.append("APP_STORE_WHATS_NEW or RELEASE_NOTES_PATH")
    if missing:
        print(f"Missing required configuration: {', '.join(missing)}", file=sys.stderr)
        return 2
    issuer_id = os.environ.get("APP_STORE_CONNECT_ISSUER_ID", "").strip() or None
    overrides = {
        item.strip()
        for item in os.environ.get("RELEASE_VERSION_OVERRIDES", "").split(",")
        if item.strip()
    }
    localized_whats_new = json.loads(
        os.environ.get("APP_STORE_WHATS_NEW_LOCALIZATIONS", "{}") or "{}"
    )
    if not isinstance(localized_whats_new, dict):
        print("APP_STORE_WHATS_NEW_LOCALIZATIONS must be a JSON object", file=sys.stderr)
        return 2
    try:
        client = Client(
            create_token(
                values["APP_STORE_CONNECT_KEY_ID"],
                values["APP_STORE_CONNECT_PRIVATE_KEY"],
                issuer_id=issuer_id,
            )
        )
        result = automate(
            client,
            values["APP_STORE_CONNECT_APP_ID"],
            whats_new,
            overrides,
            localized_whats_new,
            release_notes_path,
            os.environ.get("RELEASE_XCODE_CLOUD_RUN_ID", "").strip() or None,
            os.environ.get("RELEASE_VERSION", "").strip() or None,
            os.environ.get("RELEASE_BRANCH", "").strip() or None,
            os.environ.get("RELEASE_BUILD_NUMBER", "").strip() or None,
            os.environ.get("RELEASE_COMMIT", "").strip() or None,
        )
    except AppStoreConnectVerificationError as error:
        print(str(error), file=sys.stderr)
        return 75 if os.environ.get("RELEASE_REQUIRE_READY", "").strip() == "1" else 1
    except (AppStoreConnectError, ValueError) as error:
        print(str(error), file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2, sort_keys=True))
    if (
        os.environ.get("RELEASE_REQUIRE_READY", "").strip() == "1"
        and result.get("status", "").startswith("waiting-for-")
    ):
        return 75
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
