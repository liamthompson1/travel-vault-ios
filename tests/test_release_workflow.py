import unittest
from pathlib import Path


WORKFLOW = Path(__file__).parents[1] / ".github/workflows/automatic-release-preparation.yml"


class ReleaseWorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.workflow = WORKFLOW.read_text(encoding="utf-8")

    def test_serializes_runs_by_release_branch(self):
        self.assertIn(
            "group: automatic-release-preparation-${{ github.ref }}",
            self.workflow,
        )
        self.assertNotIn(
            "group: automatic-release-preparation-${{ github.sha }}",
            self.workflow,
        )

    def test_notification_survives_a_timed_out_preparation_job(self):
        self.assertIn("notify:\n    if: ${{ always() }}\n    needs: prepare", self.workflow)
        self.assertIn("FAILURE_REASON: ${{ needs.prepare.outputs.failure_reason }}", self.workflow)
        self.assertIn("**What to do next**", self.workflow)

    def test_workflow_reports_submission_to_apple_review(self):
        self.assertIn("has been submitted to Apple Review", self.workflow)
        self.assertNotIn("It has not been submitted to Apple Review", self.workflow)


if __name__ == "__main__":
    unittest.main()
