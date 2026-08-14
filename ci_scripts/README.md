# Release automation handoff

`ci_post_xcodebuild.sh` dispatches the private GitHub release-preparation
workflow after a successful release-candidate archive.

Configure these environment variables on the Xcode Cloud **Release Candidate**
workflow only:

| Variable | Value | Secret |
| --- | --- | --- |
| `RELEASE_AUTOMATION_ENABLED` | `1` | No |
| `RELEASE_AUTOMATION_REPOSITORY` | `AdamCockingHX/countdown-release-poc` | No |
| `RELEASE_AUTOMATION_GITHUB_TOKEN` | Fine-grained GitHub token for the repository above, with Actions write access | Yes |

Optional variables:

| Variable | Default |
| --- | --- |
| `RELEASE_AUTOMATION_WORKFLOW` | `automatic-release-preparation.yml` |
| `RELEASE_AUTOMATION_REF` | `main` |

Mark the token as secret/Keep Value Redacted. Do not configure
`RELEASE_AUTOMATION_ENABLED` on any other Xcode Cloud workflow.

When the automation moves into the Countdown GitHub repository, update
`RELEASE_AUTOMATION_REPOSITORY` and ensure the token is scoped only to that
repository.
