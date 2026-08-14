import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts.auto_prepare_release import (
    automate,
    find_processed_build,
    load_release_notes,
    main,
    newest_release_candidate,
)
from scripts.inspect_build import AppStoreConnectVerificationError


class FakeClient:
    def get(self, path, params=None):
        self.params = params
        return {
            "data": [
                {"id": "old", "attributes": {"version": "2", "uploadedDate": "2026-08-12T17:18:58Z"}},
                {"id": "new", "attributes": {"version": "3", "uploadedDate": "2026-08-13T14:05:00Z"}},
                {"id": "exact", "attributes": {"version": "4", "uploadedDate": "2026-08-13T14:06:00Z"}},
            ]
        }


class FakeCloudClient:
    def get(self, path, params=None):
        if path == "/ciProducts":
            return {"data": [{"id": "product"}]}
        return {
            "data": [
                {
                    "id": "run-4",
                    "attributes": {
                        "number": 4,
                        "createdDate": "2026-08-13T15:37:07Z",
                        "sourceCommit": {"commitSha": "commit-4"},
                        "executionProgress": "PENDING",
                        "completionStatus": None,
                    },
                    "relationships": {
                        "workflow": {"data": {"id": "workflow"}},
                        "sourceBranchOrTag": {"data": {"id": "branch"}},
                    },
                },
                {
                    "id": "run-3",
                    "attributes": {
                        "number": 3,
                        "createdDate": "2026-08-13T13:53:35Z",
                        "sourceCommit": {"commitSha": "commit-3"},
                        "executionProgress": "COMPLETE",
                        "completionStatus": "SUCCEEDED",
                    },
                    "relationships": {
                        "workflow": {"data": {"id": "workflow"}},
                        "sourceBranchOrTag": {"data": {"id": "branch"}},
                    },
                },
            ],
            "included": [
                {"id": "workflow", "attributes": {"name": "Release Candidate"}},
                {
                    "id": "branch",
                    "attributes": {"name": "release-candidate/v5.0.0"},
                },
            ],
        }


class AutomaticPreparationTests(unittest.TestCase):
    def test_newest_pending_run_blocks_an_older_successful_run(self):
        client = FakeCloudClient()

        run = newest_release_candidate(client, "app-id")
        result = automate(client, "app-id", "Notes", {"5.0.0"})

        self.assertEqual(run["number"], 4)
        self.assertEqual(result["status"], "waiting-for-xcode-cloud")
        self.assertEqual(result["xcodeCloudRun"]["number"], 4)

    def test_selects_only_build_uploaded_after_cloud_run_started(self):
        client = FakeClient()
        run = {"version": "5.0.0", "createdDate": "2026-08-13T13:53:35Z"}

        build = find_processed_build(client, "app-id", run)

        self.assertEqual(build["id"], "new")
        self.assertEqual(client.params["filter[preReleaseVersion.version]"], "5.0.0")

    def test_selects_the_exact_notified_build_number(self):
        client = FakeClient()
        run = {"version": "5.0.0", "createdDate": "2026-08-13T13:53:35Z"}

        build = find_processed_build(client, "app-id", run, "4")

        self.assertEqual(build["id"], "exact")

    def test_selects_the_exact_notified_xcode_cloud_run(self):
        client = FakeCloudClient()

        run = newest_release_candidate(client, "app-id", "run-3")

        self.assertEqual(run["number"], 3)

    def test_selects_the_xcode_cloud_run_for_the_pushed_commit(self):
        client = FakeCloudClient()

        run = newest_release_candidate(
            client, "app-id", source_commit="commit-3"
        )

        self.assertEqual(run["number"], 3)

    def test_waits_when_xcode_cloud_has_not_created_the_pushed_commit_run(self):
        result = automate(
            FakeCloudClient(),
            "app-id",
            "Notes",
            {"5.0.0"},
            expected_version="5.0.0",
            expected_branch="release-candidate/v5.0.0",
            expected_commit="not-created-yet",
        )

        self.assertEqual(result["status"], "waiting-for-xcode-cloud-run")
        self.assertEqual(result["expected"]["commit"], "not-created-yet")

    def test_loads_translated_notes_from_versioned_repository_file(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "5.0.1.json"
            path.write_text(
                json.dumps(
                    {
                        "version": "5.0.1",
                        "localizations": {
                            "en-US": {"whatsNew": "English notes"},
                            "de-DE": {"whatsNew": "German notes"},
                            "es-ES": {"whatsNew": "Spanish notes"},
                        },
                    }
                ),
                encoding="utf-8",
            )

            result = load_release_notes(f"{directory}/{{version}}.json", "5.0.1")

        self.assertEqual(result["en-US"], "English notes")
        self.assertEqual(result["de-DE"], "German notes")

    def test_final_readback_mismatch_is_retryable_for_the_workflow(self):
        environment = {
            "APP_STORE_CONNECT_APP_ID": "app-id",
            "APP_STORE_CONNECT_KEY_ID": "key-id",
            "APP_STORE_CONNECT_PRIVATE_KEY": "private-key",
            "APP_STORE_WHATS_NEW": "Notes",
            "RELEASE_REQUIRE_READY": "1",
        }
        with patch.dict(os.environ, environment, clear=True), patch(
            "scripts.auto_prepare_release.create_token", return_value="token"
        ), patch(
            "scripts.auto_prepare_release.automate",
            side_effect=AppStoreConnectVerificationError("readback not ready"),
        ):
            status = main()

        self.assertEqual(status, 75)

    def test_successful_automation_submits_the_exact_processed_build(self):
        run = {
            "id": "run-id",
            "number": 42,
            "createdDate": "2026-08-13T13:53:35Z",
            "executionProgress": "COMPLETE",
            "completionStatus": "SUCCEEDED",
            "sourceCommit": "commit-id",
            "version": "5.0.1",
            "branch": "release-candidate/v5.0.1",
        }
        build = {"id": "build-id", "attributes": {"version": "42"}}
        submission = {
            "selectedBuild": build,
            "actions": {"submittedForReview": True},
        }
        client = object()
        with patch(
            "scripts.auto_prepare_release.newest_release_candidate",
            return_value=run,
        ), patch(
            "scripts.auto_prepare_release.find_processed_build",
            return_value=build,
        ), patch(
            "scripts.auto_prepare_release.submit_for_review",
            return_value=submission,
        ) as submit:
            result = automate(
                client,
                "app-id",
                "Notes",
                set(),
                expected_version="5.0.1",
                expected_branch="release-candidate/v5.0.1",
                expected_commit="commit-id",
            )

        submit.assert_called_once_with(
            client,
            "app-id",
            "5.0.1",
            "42",
            "Notes",
            False,
            None,
        )
        self.assertEqual(result["automation"]["status"], "submitted-for-review")
        self.assertTrue(result["automation"]["submittedForReview"])


if __name__ == "__main__":
    unittest.main()
