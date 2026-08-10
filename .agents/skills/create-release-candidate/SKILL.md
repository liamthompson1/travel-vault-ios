---
name: create-release-candidate
description: Create a release-candidate Git branch and commit the iOS app marketing-version bump. Use when the user asks to cut, prepare, start, or create a release or release candidate for the Countdown iOS app, with an explicit semantic version or by incrementing the current patch version.
---

# Create Release Candidate

Create one branch named `release-candidate/vX.Y.Z` and one commit that updates
the committed Xcode project's `MARKETING_VERSION` values to `X.Y.Z`.

## Inputs

- Accept an optional version in `X.Y.Z` or `vX.Y.Z` form.
- When no version is supplied, increment the patch component of the current
  version. For example, `5.2.9` becomes `5.2.10`.
- Use the current checked-out commit as the branch base unless the user names a
  different base branch.

## Workflow

1. Run from the repository root containing `Countdown.xcodeproj`.
2. Check `git status --porcelain`. Stop without changing anything if the
   working tree or index is not clean.
3. If the user supplied a base branch, switch to it before calculating the
   version. Do not pull, merge, rebase, or reset unless explicitly requested.
4. Calculate and validate the next version without editing files:

   ```sh
   python3 .agents/skills/create-release-candidate/scripts/update_marketing_version.py --dry-run
   ```

   Pass `--version X.Y.Z` when the user supplied a version. Read
   `NEXT_VERSION` from the output.
5. Form the branch name `release-candidate/v${NEXT_VERSION}`. Check both local
   refs and `origin` for an existing branch. Stop if either exists; never reuse
   or overwrite a release-candidate branch.
6. Create and switch to the branch:

   ```sh
   git switch -c release-candidate/vX.Y.Z
   ```

7. Apply the version update using the same arguments as the dry run, without
   `--dry-run`:

   ```sh
   python3 .agents/skills/create-release-candidate/scripts/update_marketing_version.py --version X.Y.Z
   ```

8. Verify that `Countdown.xcodeproj/project.pbxproj` is the only changed path.
   Inspect the diff and confirm every changed line is a `MARKETING_VERSION`
   assignment. Do not change `CURRENT_PROJECT_VERSION`.
9. Stage only `Countdown.xcodeproj/project.pbxproj` and commit once:

   ```sh
   git commit -m "Set version to X.Y.Z"
   ```

10. Confirm the active branch, commit, and clean worktree. Do not push or open a
    pull request unless the user separately requests it.

## Failure handling

- Reject malformed, equal, or lower explicit versions.
- Reject inconsistent existing `MARKETING_VERSION` values.
- If anything fails after branch creation, do not commit partial changes.
  Report the active branch and exact remaining diff.
