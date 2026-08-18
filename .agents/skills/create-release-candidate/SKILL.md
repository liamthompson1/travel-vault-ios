---
name: create-release-candidate
description: Create a release-candidate Git branch, update the iOS app marketing version, and prepare customer-facing App Store release notes. Use when the user asks to cut, prepare, start, or create a release or release candidate for the Countdown iOS app, with an explicit semantic version or by incrementing the current patch version.
---

# Create Release Candidate

Create one branch named `release-candidate/vX.Y.Z` and one commit that updates
the committed Xcode project's `MARKETING_VERSION` values to `X.Y.Z` and adds
the approved, localized App Store release notes at `release-notes/X.Y.Z.json`.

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

8. Read `.agents/prompts/app-store-whats-new.md` in full. Summarize the changes
   since the release-candidate base using the available Git history, then apply
   that prompt to produce App Store-ready JSON for `en-US`, `de-DE`, and
   `es-ES`. Do not invent customer-facing changes. When the evidence is weak or
   contains only internal work or fixes, use the prompt's exact localized
   fallback values.
9. Write the generated JSON to `release-notes/X.Y.Z.json`. Present all three
   translations to the user for confirmation before committing. Revise them if
   requested.
10. Validate the document:

   ```sh
   python3 .agents/skills/create-release-candidate/scripts/validate_release_notes.py \
     --version X.Y.Z release-notes/X.Y.Z.json
   ```

   Stop if the version differs, a required locale is missing, an unexpected
   locale is present, or any `whatsNew` value is empty or exceeds App Store
   Connect's 4,000-character limit.
11. Verify that only `Countdown.xcodeproj/project.pbxproj` and
   `release-notes/X.Y.Z.json` changed. Inspect the project diff and confirm every
   changed project line is a `MARKETING_VERSION` assignment. Do not change
   `CURRENT_PROJECT_VERSION`.
12. Stage only those two paths and commit once:

   ```sh
   git commit -m "Prepare release X.Y.Z"
   ```

13. Confirm the active branch, commit, and clean worktree. Do not push or open a
    pull request unless the user separately requests it.

## Failure handling

- Reject malformed, equal, or lower explicit versions.
- Reject inconsistent existing `MARKETING_VERSION` values.
- If anything fails after branch creation, do not commit partial changes.
  Report the active branch and exact remaining diff.
