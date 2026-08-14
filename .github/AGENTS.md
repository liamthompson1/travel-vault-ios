# GitHub workflow guidance

## Release preparation

`workflows/automatic-release-preparation.yml` is the handoff from a pushed
release-candidate branch to App Store Connect.

- Keep the trigger limited to pushes matching `release-candidate/vX.Y.Z`.
- Do not add a recurring schedule. Each pushed commit owns one bounded run.
- Correlate Xcode Cloud by the exact pushed commit and branch. Never fall back
  to a merely recent successful build.
- Keep readiness checks bounded and configurable. A not-yet-created Xcode run,
  an incomplete run, and an unprocessed App Store build are retryable states.
- The terminal automated state is a verified App Review submission. Submit only
  after the exact build and managed release notes have been read back, and make
  reruns recognise an already-submitted review rather than submitting twice.
- Keep success and failure notifications deduplicated per pushed commit.
- Serialize runs for the same release branch, and keep notification work in a
  separate job so a timed-out preparation job can still report once.
- Include the actual failure and a concrete next action in failure
  notifications.
- Never print App Store Connect credentials or private-key material.
- Pin third-party actions to full commit SHAs.

Changing this workflow on a release-candidate branch triggers another release
run. Prepare workflow changes on a non-release branch unless a new build is
intended.
