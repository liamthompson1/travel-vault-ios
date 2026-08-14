# Release automation test guidance

Run the automation tests with:

```sh
python3 -m unittest discover -s tests -v
```

Keep tests deterministic and use fake App Store Connect clients. Do not make
network requests.

Changes to release automation should cover the relevant cases below:

- exact branch, commit, Xcode Cloud run and build correlation;
- Xcode run not created, still running, failed and successful;
- App Store build processing delay and exact build-number selection;
- valid next patch, minor and major versions plus rejected skips and downgrades;
- missing or malformed localized release notes;
- version absent, already in Prepare for Submission, already Ready for Review,
  and already submitted or under review;
- existing build, localization and draft submission reuse;
- partial failure followed by an idempotent retry;
- bounded transient API retries plus final App Store state verification; and
- one verified submission plus idempotent success without a second submission
  on rerun.
