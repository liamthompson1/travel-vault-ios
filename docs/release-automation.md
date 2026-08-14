# Release automation

Pushing a `release-candidate/vX.Y.Z` branch currently starts both Xcode Cloud
and the GitHub release workflow. The GitHub workflow matches the Xcode Cloud
run to the exact pushed branch and commit.

## Why there is a timer

There are two separate completion points:

1. **Xcode Cloud finishes the build.** We know when this happens. An Xcode Cloud
   post-build script can trigger a GitHub dispatch at this point.
2. **App Store Connect finishes processing the uploaded build.** This happens
   after Xcode Cloud has finished. Apple does not provide this workflow with an
   exact completion time, and the build cannot be attached or submitted until
   it becomes App Store eligible.

The timer covers the second, unpredictable delay. It is not a recurring
schedule and does not poll forever. One workflow run checks after 2, 5, and 10
minutes elapsed, then stops and sends one actionable failure notification if
the exact build is still unavailable.

Triggering from Xcode Cloud build completion would remove the time spent
waiting for the first milestone, but it would not remove the App Store
processing delay. The bounded App Store checks are still required. With the
current push trigger, the same checks also cover the time Xcode Cloud spends
building. A post-build dispatch would also require an authenticated GitHub
credential in Xcode Cloud; the current push trigger does not.

When the exact build is ready, the workflow:

1. validates the candidate version;
2. reads `release-notes/X.Y.Z.json`;
3. attaches or replaces the App Store build;
4. creates or updates the English, German and Spanish What's New records while
   preserving any other locales;
5. creates or reuses the Ready for Review draft;
6. reads everything back from Apple to verify the exact build, release notes
   and draft submission;
7. submits that verified draft to Apple Review; and
8. reads the submission back and confirms it has left Ready for Review.

A successful run creates one GitHub issue telling the pusher that App Store
Connect accepted the submission. If preparation or submission cannot finish,
it creates one failure issue instead. Notifications are deduplicated per pushed
commit. Failure issues include the reported reason, a link to the run and the
next action to take. Runs for the same release branch are serialized, transient
App Store Connect failures receive bounded retries, and notification runs
separately so a preparation timeout can still be reported. Reruns verify an
existing submission instead of submitting the same version twice.

## Repository configuration

Configure these GitHub Actions secrets:

- `APP_STORE_CONNECT_KEY_ID`
- `APP_STORE_CONNECT_PRIVATE_KEY`
- `APP_STORE_CONNECT_ISSUER_ID` when the key uses an issuer

Configure these GitHub Actions variables:

- `APP_STORE_CONNECT_APP_ID` — `915429488`
- `RELEASE_VERSION_OVERRIDES` — optional comma-separated versions for an
  intentional skip beyond the next patch, next minor, or next major
- `RELEASE_CHECK_DELAYS_SECONDS` — optional incremental delays; defaults to
  `120 180 300`, producing checks at 2, 5, and 10 minutes elapsed

The workflow reads its release notes from the pushed branch, so it requires no
GitHub personal access token and no Xcode Cloud environment variables.
