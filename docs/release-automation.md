# Release automation

Pushing a `release-candidate/vX.Y.Z` branch starts both Xcode Cloud and the
GitHub release-preparation workflow. The GitHub workflow matches the Xcode
Cloud run to the pushed commit, then checks App Store Connect after 2, 5, and
10 minutes elapsed.

When the exact build is ready, the workflow:

1. validates the candidate version;
2. reads `release-notes/X.Y.Z.json`;
3. attaches or replaces the App Store build;
4. creates or updates the English, German and Spanish What's New records while
   preserving any other locales;
5. creates or reuses the Ready for Review draft; and
6. reads everything back from Apple to verify the exact build, release notes
   and draft submission.

It never submits the version to Apple Review. A successful preparation creates
one GitHub issue telling the pusher that the release is Ready for Review. If
preparation cannot finish, it creates one failure issue instead. Notifications
are deduplicated per pushed commit. Failure issues include the reported reason,
a link to the run and the next action to take. Runs for the same release branch
are serialized, transient App Store Connect failures receive bounded retries,
and notification runs separately so a preparation timeout can still be
reported.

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
