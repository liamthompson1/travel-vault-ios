import base64
import io
import json
import unittest
import urllib.error
from unittest.mock import patch

from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives import serialization

from scripts.inspect_build import (
    AppStoreConnectError,
    Client,
    create_token,
    delete_test_version,
    ensure_version,
    prepare_ready_for_review,
    select_build,
    submit_for_review,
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


class ClientRetryTests(unittest.TestCase):
    def test_retries_transient_http_errors_then_succeeds(self):
        error = urllib.error.HTTPError(
            "https://example.test",
            429,
            "rate limited",
            {"Retry-After": "0"},
            io.BytesIO(b'{"errors": []}'),
        )
        response = io.BytesIO(b'{"data": []}')
        response.status = 200

        with patch("urllib.request.urlopen", side_effect=[error, response]) as urlopen:
            result = Client("token", retry_delays=(0,)).get("/apps")

        self.assertEqual(result, {"data": []})
        self.assertEqual(urlopen.call_count, 2)

    def test_reports_network_failure_after_bounded_retries(self):
        with patch(
            "urllib.request.urlopen",
            side_effect=urllib.error.URLError("offline"),
        ) as urlopen:
            with self.assertRaisesRegex(AppStoreConnectError, "after 3 attempts"):
                Client("token", retry_delays=(0, 0)).get("/apps")

        self.assertEqual(urlopen.call_count, 3)

    def test_submits_a_review_submission_with_apple_submitted_attribute(self):
        client = Client("token")
        response = {
            "data": {
                "id": "submission-id",
                "attributes": {"state": "WAITING_FOR_REVIEW"},
            }
        }
        with patch.object(client, "request", return_value=response) as request:
            result = client.submit_review_submission("submission-id")

        request.assert_called_once_with(
            "PATCH",
            "/reviewSubmissions/submission-id",
            body={
                "data": {
                    "type": "reviewSubmissions",
                    "id": "submission-id",
                    "attributes": {"submitted": True},
                }
            },
        )
        self.assertEqual(result["attributes"]["state"], "WAITING_FOR_REVIEW")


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
    def __init__(
        self,
        *,
        version_exists=True,
        attached_build_id="old-build-id",
        empty_submission=False,
        fail_item_once=False,
        fail_submit_once=False,
    ):
        self.mutations = []
        self.version_exists = version_exists
        self.attached_build_id = attached_build_id
        self.localizations = (
            {"en-GB": {"id": "localization-id", "whatsNew": "Old notes"}}
            if version_exists
            else {}
        )
        self.submission_id = "submission-id" if empty_submission else None
        self.submission_item_exists = False
        self.review_state = "READY_FOR_REVIEW" if empty_submission else None
        self.version_state = "PREPARE_FOR_SUBMISSION"
        self.fail_item_once = fail_item_once
        self.fail_submit_once = fail_submit_once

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
                            "appVersionState": self.version_state,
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
        if path == "/appStoreVersions/version-id":
            return {
                "data": {
                    "id": "version-id",
                    "attributes": {
                        "versionString": "5.0.1",
                        "appVersionState": self.version_state,
                    },
                    "relationships": {
                        "build": {
                            "data": None
                            if self.attached_build_id is None
                            else {"type": "builds", "id": self.attached_build_id}
                        }
                    },
                }
            }
        if path == "/appStoreVersions/version-id/appStoreVersionLocalizations":
            return {
                "data": [
                    {
                        "id": item["id"],
                        "attributes": {"locale": locale, "whatsNew": item["whatsNew"]},
                    }
                    for locale, item in self.localizations.items()
                ]
            }
        if path == "/apps/app-id/reviewSubmissions":
            if self.submission_id is None:
                return {"data": []}
            return {
                "data": [
                    {
                        "id": self.submission_id,
                        "attributes": {"platform": "IOS", "state": self.review_state},
                    }
                ]
            }
        if path == "/reviewSubmissions/submission-id":
            return {
                "data": {
                    "id": "submission-id",
                    "attributes": {"platform": "IOS", "state": self.review_state},
                }
            }
        if path == "/reviewSubmissions/submission-id/items":
            if not self.submission_item_exists:
                return {"data": []}
            return {
                "data": [
                    {
                        "id": "item-id",
                        "attributes": {"state": "READY_FOR_REVIEW"},
                        "relationships": {
                            "appStoreVersion": {
                                "data": {"type": "appStoreVersions", "id": "version-id"}
                            }
                        },
                    }
                ]
            }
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
        localization_id = f"localization-{locale}"
        if locale == "en-GB":
            localization_id = "localization-id"
        self.localizations[locale] = {"id": localization_id, "whatsNew": whats_new}
        return {"id": localization_id}

    def delete_app_store_version(self, version_id):
        self.mutations.append(("delete_app_store_version", version_id))
        self.version_exists = False

    def update_version_localization(self, localization_id, whats_new):
        self.mutations.append(
            ("update_version_localization", localization_id, whats_new)
        )
        for item in self.localizations.values():
            if item["id"] == localization_id:
                item["whatsNew"] = whats_new
        return {"id": localization_id}

    def attach_build(self, version_id, build_id):
        self.mutations.append(("attach_build", version_id, build_id))
        self.attached_build_id = build_id

    def create_review_submission(self, app_id):
        self.mutations.append(("create_review_submission", app_id))
        self.submission_id = "submission-id"
        self.review_state = "READY_FOR_REVIEW"
        return {"id": "submission-id", "attributes": {"state": "READY_FOR_REVIEW"}}

    def create_review_submission_item(self, submission_id, version_id):
        self.mutations.append(("create_review_submission_item", submission_id, version_id))
        if self.fail_item_once:
            self.fail_item_once = False
            raise AppStoreConnectError("simulated item creation failure")
        self.submission_item_exists = True
        self.version_state = "READY_FOR_REVIEW"
        return {"id": "item-id", "attributes": {"state": "READY_FOR_REVIEW"}}

    def submit_review_submission(self, submission_id):
        self.mutations.append(("submit_review_submission", submission_id, True))
        self.review_state = "WAITING_FOR_REVIEW"
        self.version_state = "WAITING_FOR_REVIEW"
        if self.fail_submit_once:
            self.fail_submit_once = False
            raise AppStoreConnectError("simulated lost submission response")
        return {
            "id": submission_id,
            "attributes": {"state": "WAITING_FOR_REVIEW"},
        }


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
            result["verification"]["submissionState"], "READY_FOR_REVIEW"
        )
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

    def test_creates_every_translated_locale_and_preserves_unmanaged_locales(self):
        client = FakeClient()
        client.localizations["fr-FR"] = {
            "id": "localization-fr-FR",
            "whatsNew": "Texte existant",
        }

        result = prepare_ready_for_review(
            client,
            "app-id",
            "5.0.1",
            "42",
            "English notes",
            localized_whats_new={
                "en-US": "English notes",
                "de-DE": "Deutsche Hinweise",
                "es-ES": "Notas en español",
            },
        )

        self.assertEqual(
            set(result["actions"]["whatsNewCreatedLocales"]),
            {"en-US", "de-DE", "es-ES"},
        )
        self.assertEqual(client.localizations["fr-FR"]["whatsNew"], "Texte existant")
        self.assertEqual(
            result["verification"]["verifiedLocales"],
            ["de-DE", "en-GB", "en-US", "es-ES"],
        )

    def test_retry_reuses_submission_created_before_partial_failure(self):
        client = FakeClient(fail_item_once=True)

        with self.assertRaisesRegex(AppStoreConnectError, "simulated"):
            prepare_ready_for_review(
                client, "app-id", "5.0.1", "42", "New countdown features"
            )
        result = prepare_ready_for_review(
            client, "app-id", "5.0.1", "42", "New countdown features"
        )

        self.assertEqual(
            client.mutations.count(("create_review_submission", "app-id")), 1
        )
        self.assertFalse(result["actions"]["draftSubmissionCreated"])
        self.assertTrue(result["actions"]["draftSubmissionItemCreated"])
        self.assertEqual(result["verification"]["submissionId"], "submission-id")

    def test_final_readback_rejects_an_unattached_build(self):
        client = FakeClient()

        def ignore_attachment(version_id, build_id):
            client.mutations.append(("attach_build", version_id, build_id))

        client.attach_build = ignore_attachment

        with self.assertRaisesRegex(AppStoreConnectError, "Final App Store verification"):
            prepare_ready_for_review(
                client, "app-id", "5.0.1", "42", "New countdown features"
            )

    def test_submits_the_verified_draft_to_apple_review(self):
        client = FakeClient()

        result = submit_for_review(
            client, "app-id", "5.0.1", "42", "New countdown features"
        )

        self.assertIn(
            ("submit_review_submission", "submission-id", True), client.mutations
        )
        self.assertTrue(result["actions"]["submittedForReview"])
        self.assertFalse(result["actions"]["alreadySubmitted"])
        self.assertEqual(result["verification"]["submissionState"], "WAITING_FOR_REVIEW")
        self.assertEqual(result["verification"]["versionState"], "WAITING_FOR_REVIEW")

    def test_rerun_does_not_submit_an_already_submitted_version_twice(self):
        client = FakeClient()
        submit_for_review(
            client, "app-id", "5.0.1", "42", "New countdown features"
        )

        result = submit_for_review(
            client, "app-id", "5.0.1", "42", "New countdown features"
        )

        self.assertEqual(
            client.mutations.count(
                ("submit_review_submission", "submission-id", True)
            ),
            1,
        )
        self.assertTrue(result["actions"]["alreadySubmitted"])
        self.assertTrue(result["actions"]["submittedForReview"])

    def test_rerun_recovers_when_submission_succeeded_but_response_was_lost(self):
        client = FakeClient(fail_submit_once=True)

        with self.assertRaisesRegex(AppStoreConnectError, "lost submission response"):
            submit_for_review(
                client, "app-id", "5.0.1", "42", "New countdown features"
            )
        result = submit_for_review(
            client, "app-id", "5.0.1", "42", "New countdown features"
        )

        self.assertEqual(
            client.mutations.count(
                ("submit_review_submission", "submission-id", True)
            ),
            1,
        )
        self.assertTrue(result["actions"]["alreadySubmitted"])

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
