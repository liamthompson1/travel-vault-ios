import base64
import json
import unittest

from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives import serialization

from scripts.inspect_build import (
    AppStoreConnectError,
    create_token,
    delete_test_version,
    ensure_version,
    prepare_ready_for_review,
    select_build,
    validate_candidate_version,
)


def decode_segment(segment: str) -> dict:
    segment += "=" * (-len(segment) % 4)
    return json.loads(base64.urlsafe_b64decode(segment))


class TokenTests(unittest.TestCase):
    def test_individual_token_uses_subject_instead_of_issuer(self):
        key = ec.generate_private_key(ec.SECP256R1())
        pem = key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        ).decode()
        token = create_token("KEY123", pem, now=1_000)
        header, payload, signature = token.split(".")

        self.assertEqual(decode_segment(header)["kid"], "KEY123")
        self.assertEqual(decode_segment(payload)["sub"], "user")
        self.assertNotIn("iss", decode_segment(payload))
        self.assertEqual(decode_segment(payload)["exp"], 2_200)
        self.assertEqual(len(base64.urlsafe_b64decode(signature + "==")), 64)

    def test_team_token_uses_issuer_instead_of_subject(self):
        key = ec.generate_private_key(ec.SECP256R1())
        pem = key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,
            serialization.NoEncryption(),
        ).decode()
        token = create_token("KEY123", pem, issuer_id="ISSUER456", now=1_000)
        payload = decode_segment(token.split(".")[1])

        self.assertEqual(payload["iss"], "ISSUER456")
        self.assertNotIn("sub", payload)


class BuildSelectionTests(unittest.TestCase):
    def test_selects_newest_build_when_number_is_omitted(self):
        builds = [
            {"id": "old", "attributes": {"version": "1", "uploadedDate": "2026-01-01"}},
            {"id": "new", "attributes": {"version": "2", "uploadedDate": "2026-01-02"}},
        ]
        self.assertEqual(select_build(builds, None)["id"], "new")

    def test_selects_exact_build_number(self):
        builds = [{"id": "chosen", "attributes": {"version": "42"}}]
        self.assertEqual(select_build(builds, "42")["id"], "chosen")

    def test_rejects_missing_exact_build(self):
        with self.assertRaises(AppStoreConnectError):
            select_build([], "42")


class VersionValidationTests(unittest.TestCase):
    def test_accepts_exact_next_patch(self):
        result = validate_candidate_version("5.0.0", "5.0.1")

        self.assertEqual(result["status"], "valid-next-patch")
        self.assertEqual(result["expectedVersion"], "5.0.1")

    def test_accepts_next_minor(self):
        result = validate_candidate_version("5.0.7", "5.1.0")

        self.assertEqual(result["status"], "valid-next-minor")

    def test_accepts_next_major(self):
        result = validate_candidate_version("4.7.8", "5.0.0")

        self.assertEqual(result["status"], "valid-next-major")

    def test_rejects_equal_or_older_candidate(self):
        for candidate in ("5.0.0", "4.9.9"):
            with self.subTest(candidate=candidate):
                with self.assertRaisesRegex(AppStoreConnectError, "must be newer"):
                    validate_candidate_version("5.0.0", candidate)

    def test_version_jump_requires_explicit_override(self):
        for candidate in ("5.0.2", "5.1.1", "5.2.0", "7.0.0"):
            with self.subTest(candidate=candidate):
                with self.assertRaisesRegex(AppStoreConnectError, "skips"):
                    validate_candidate_version("5.0.0", candidate)

                result = validate_candidate_version(
                    "5.0.0", candidate, allow_version_jump=True
                )
                self.assertEqual(result["status"], "override-approved")

    def test_accepts_historical_two_component_live_version(self):
        result = validate_candidate_version(
            "3.3", "5.0.1", allow_version_jump=True
        )

        self.assertEqual(result["liveVersion"], "3.3")
        self.assertEqual(result["expectedVersion"], "3.3.1")
        self.assertEqual(result["status"], "override-approved")

    def test_rejects_non_semantic_version(self):
        with self.assertRaisesRegex(AppStoreConnectError, "semantic version"):
            validate_candidate_version("5.0.0", "v5.0.1")


class FakeClient:
    def __init__(self, *, version_exists=True, attached_build_id="old-build-id"):
        self.mutations = []
        self.version_exists = version_exists
        self.attached_build_id = attached_build_id
        self.localization_exists = version_exists

    def get(self, path, params=None):
        if path == "/apps/app-id":
            return {
                "data": {
                    "id": "app-id",
                    "attributes": {
                        "name": "Countdown",
                        "bundleId": "com.example",
                        "primaryLocale": "en-GB",
                    },
                }
            }
        if path == "/builds":
            return {
                "data": [
                    {
                        "id": "build-id",
                        "attributes": {
                            "version": "42",
                            "uploadedDate": "2026-08-12T00:00:00Z",
                            "processingState": "VALID",
                            "buildAudienceType": "APP_STORE_ELIGIBLE",
                        },
                    }
                ]
            }
        if path == "/apps/app-id/appStoreVersions":
            if "filter[versionString]" not in (params or {}):
                return {
                    "data": [
                        {
                            "id": "live-version-id",
                            "attributes": {
                                "versionString": "5.0.0",
                                "appVersionState": "READY_FOR_DISTRIBUTION",
                                "appStoreState": "READY_FOR_DISTRIBUTION",
                            },
                        }
                    ]
                }
            if not self.version_exists:
                return {"data": []}
            return {
                "data": [
                    {
                        "id": "version-id",
                        "attributes": {
                            "versionString": "5.0.1",
                            "appVersionState": "PREPARE_FOR_SUBMISSION",
                            "releaseType": "MANUAL",
                        },
                        "relationships": {
                            "build": {
                                "data": None
                                if self.attached_build_id is None
                                else {"type": "builds", "id": self.attached_build_id}
                            }
                        },
                    }
                ]
            }
        if path == "/appStoreVersions/version-id/appStoreVersionLocalizations":
            if not self.localization_exists:
                return {"data": []}
            return {
                "data": [
                    {
                        "id": "localization-id",
                        "attributes": {"locale": "en-GB", "whatsNew": "Old notes"},
                    }
                ]
            }
        if path == "/apps/app-id/reviewSubmissions":
            return {"data": []}
        raise AssertionError(f"Unexpected GET {path}")

    def create_app_store_version(self, app_id, version):
        self.mutations.append(("create_app_store_version", app_id, version, "MANUAL"))
        self.version_exists = True
        return {
            "id": "version-id",
            "attributes": {
                "versionString": version,
                "appVersionState": "PREPARE_FOR_SUBMISSION",
                "releaseType": "MANUAL",
            },
        }

    def create_version_localization(self, version_id, locale, whats_new):
        self.mutations.append(
            ("create_version_localization", version_id, locale, whats_new)
        )
        self.localization_exists = True
        return {"id": "localization-id"}

    def delete_app_store_version(self, version_id):
        self.mutations.append(("delete_app_store_version", version_id))
        self.version_exists = False

    def update_version_localization(self, localization_id, whats_new):
        self.mutations.append(
            ("update_version_localization", localization_id, whats_new)
        )
        return {"id": localization_id}

    def attach_build(self, version_id, build_id):
        self.mutations.append(("attach_build", version_id, build_id))

    def create_review_submission(self, app_id):
        self.mutations.append(("create_review_submission", app_id))
        return {"id": "submission-id", "attributes": {"state": "READY_FOR_REVIEW"}}

    def create_review_submission_item(self, submission_id, version_id):
        self.mutations.append(("create_review_submission_item", submission_id, version_id))
        return {"id": "item-id", "attributes": {"state": "READY_FOR_REVIEW"}}


class PreparationTests(unittest.TestCase):
    def test_ensure_version_creates_manual_version_without_attaching_build(self):
        client = FakeClient(version_exists=False)
        result = ensure_version(client, "app-id", "5.0.1", "42")

        self.assertEqual(
            client.mutations,
            [("create_app_store_version", "app-id", "5.0.1", "MANUAL")],
        )
        self.assertTrue(result["actions"]["versionCreated"])
        self.assertEqual(result["actions"]["releaseType"], "MANUAL")

    def test_prepares_draft_without_submitting(self):
        client = FakeClient()
        result = prepare_ready_for_review(
            client, "app-id", "5.0.1", "42", "New countdown features"
        )

        self.assertEqual(
            client.mutations,
            [
                (
                    "update_version_localization",
                    "localization-id",
                    "New countdown features",
                ),
                ("attach_build", "version-id", "build-id"),
                ("create_review_submission", "app-id"),
                ("create_review_submission_item", "submission-id", "version-id"),
            ],
        )
        self.assertFalse(result["actions"]["versionCreated"])
        self.assertTrue(result["actions"]["whatsNewChanged"])
        self.assertEqual(
            result["actions"]["whatsNewLocalizations"][0]["locale"], "en-GB"
        )
        self.assertEqual(result["actions"]["submissionState"], "READY_FOR_REVIEW")
        self.assertFalse(result["actions"]["submittedForReview"])
        self.assertEqual(result["appStoreVersion"]["attachedBuildId"], "build-id")
        self.assertEqual(
            result["appStoreVersion"]["appVersionState"], "READY_FOR_REVIEW"
        )
        self.assertTrue(result["readiness"]["selectedBuildAlreadyAttached"])

    def test_full_preparation_creates_missing_version_and_localization(self):
        client = FakeClient(version_exists=False)
        result = prepare_ready_for_review(
            client, "app-id", "5.0.1", "42", "First release notes"
        )

        self.assertEqual(
            client.mutations[:3],
            [
                ("create_app_store_version", "app-id", "5.0.1", "MANUAL"),
                (
                    "create_version_localization",
                    "version-id",
                    "en-GB",
                    "First release notes",
                ),
                ("attach_build", "version-id", "build-id"),
            ],
        )
        self.assertTrue(result["actions"]["versionCreated"])
        self.assertTrue(result["actions"]["whatsNewLocalizationCreated"])
        self.assertFalse(result["actions"]["submittedForReview"])

    def test_rejects_empty_whats_new_before_mutating(self):
        client = FakeClient()

        with self.assertRaisesRegex(AppStoreConnectError, "What's New"):
            prepare_ready_for_review(client, "app-id", "5.0.1", "42", "  ")

        self.assertEqual(client.mutations, [])


class DeletionTests(unittest.TestCase):
    def test_deletes_only_matching_unattached_unsubmitted_test_version(self):
        client = FakeClient(attached_build_id=None)

        result = delete_test_version(client, "app-id", "5.0.1", "version-id")

        self.assertEqual(
            client.mutations, [("delete_app_store_version", "version-id")]
        )
        self.assertEqual(result["deleted"]["type"], "appStoreVersions")
        self.assertEqual(result["preserved"]["appId"], "app-id")

    def test_refuses_to_delete_version_with_attached_build(self):
        client = FakeClient(attached_build_id="build-id")

        with self.assertRaisesRegex(AppStoreConnectError, "attached build"):
            delete_test_version(client, "app-id", "5.0.1", "version-id")

        self.assertEqual(client.mutations, [])

    def test_refuses_to_delete_wrong_record_id(self):
        client = FakeClient(attached_build_id=None)

        with self.assertRaisesRegex(AppStoreConnectError, "ID mismatch"):
            delete_test_version(client, "app-id", "5.0.1", "wrong-id")

        self.assertEqual(client.mutations, [])


if __name__ == "__main__":
    unittest.main()
