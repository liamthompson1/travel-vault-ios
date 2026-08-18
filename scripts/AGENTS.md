# Release automation script guidance

## Responsibilities

- `auto_prepare_release.py` correlates the pushed commit with Xcode Cloud,
  waits for the exact App Store-eligible build, loads versioned release notes,
  prepares the App Store version, and submits its verified review draft.
- `inspect_build.py` owns App Store Connect authentication, version validation,
  build selection, metadata updates, build attachment, creation or reuse of a
  Ready for Review draft, and the final review submission.

## Safety invariants

- Submit only the verified review submission for the exact release version and
  build. Treat a submitted review as idempotent success on a rerun.
- Match the marketing version, release-candidate branch, source commit, Xcode
  Cloud run and App Store build number before mutating App Store state.
- Accept only the next patch, next minor ending in `.0`, or next major ending in
  `.0.0`. Other jumps require an explicit version-specific override.
- Treat `PREPARE_FOR_SUBMISSION` and `READY_FOR_REVIEW` as mutable. Refuse to
  modify submitted versions; only verify and report their existing state.
- Preserve idempotency: rerunning after a partial failure must reuse existing
  versions, localizations, attached builds and draft submission items.
- Create every localization present in the versioned release notes, and leave
  other App Store localizations unchanged rather than replacing them with an
  English fallback.
- Retry bounded transient App Store Connect failures. Re-read and verify the
  version, exact build, managed localizations and Ready for Review item before
  reporting success.
- Validate release-note version, locale coverage and non-empty text before
  updating metadata.
- Exit `75` only for retryable readiness states, `0` only when preparation is
  complete, and nonzero for terminal/configuration failures. Treat a final
  readback that has not converged yet as retryable readiness.
- Keep API errors actionable without including credentials or private keys.

Any behaviour change requires focused tests in `../tests`.
