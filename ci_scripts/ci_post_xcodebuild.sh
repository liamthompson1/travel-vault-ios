#!/bin/zsh

# Trigger the App Store preparation workflow once a release-candidate archive
# has completed successfully in Xcode Cloud.

set -euo pipefail

if [[ "${RELEASE_AUTOMATION_ENABLED:-}" != "1" ]]; then
  echo "Release automation is not enabled for this Xcode Cloud workflow."
  exit 0
fi

if [[ "${CI_XCODEBUILD_ACTION:-}" != "archive" ]]; then
  echo "Skipping release automation for action ${CI_XCODEBUILD_ACTION:-unknown}."
  exit 0
fi

if [[ "${CI_XCODEBUILD_EXIT_CODE:-1}" != "0" ]]; then
  echo "Skipping release automation because xcodebuild did not succeed."
  exit 0
fi

branch="${CI_BRANCH:-}"
if [[ ! "$branch" =~ '^release-candidate/v([0-9]+\.[0-9]+\.[0-9]+)$' ]]; then
  echo "Skipping release automation for branch ${branch:-unknown}."
  exit 0
fi

required=(
  CI_BUILD_ID
  CI_BUILD_NUMBER
  CI_COMMIT
  RELEASE_AUTOMATION_GITHUB_TOKEN
  RELEASE_AUTOMATION_REPOSITORY
)
for name in "${required[@]}"; do
  if [[ -z "${(P)name:-}" ]]; then
    echo "Missing required Xcode Cloud environment variable: $name" >&2
    exit 1
  fi
done

version="${branch#release-candidate/v}"
workflow="${RELEASE_AUTOMATION_WORKFLOW:-automatic-release-preparation.yml}"
workflow_ref="${RELEASE_AUTOMATION_REF:-main}"
api_url="https://api.github.com/repos/${RELEASE_AUTOMATION_REPOSITORY}/actions/workflows/${workflow}/dispatches"
payload="$(/usr/bin/python3 - "$workflow_ref" "$version" "$CI_BUILD_NUMBER" "$CI_BUILD_ID" "$branch" "$CI_COMMIT" "${CI_BUILD_URL:-}" <<'PY'
import json
import sys

ref, version, build_number, run_id, branch, commit, build_url = sys.argv[1:]
print(json.dumps({
    "ref": ref,
    "inputs": {
        "version": version,
        "build_number": build_number,
        "xcode_cloud_run_id": run_id,
        "branch": branch,
        "commit": commit,
        "xcode_cloud_url": build_url,
    },
}))
PY
)"

/usr/bin/curl --fail-with-body --silent --show-error \
  --request POST \
  --header "Accept: application/vnd.github+json" \
  --header "Authorization: Bearer ${RELEASE_AUTOMATION_GITHUB_TOKEN}" \
  --header "X-GitHub-Api-Version: 2022-11-28" \
  --data "$payload" \
  "$api_url"

echo "Triggered release preparation for version $version, build $CI_BUILD_NUMBER."
