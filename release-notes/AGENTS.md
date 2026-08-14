# App Store release-note guidance

Release-note files are generated as part of the `create-release-candidate`
skill and are consumed directly by the release automation.

- Name each file `X.Y.Z.json` and make its top-level `version` match exactly.
- Include exactly `en-US`, `de-DE` and `es-ES` under `localizations`.
- Each locale contains one non-empty `whatsNew` string of at most 4,000
  characters.
- Describe customer-facing changes in upbeat, natural language.
- Do not list internal work or detailed bug fixes that could reduce customer
  confidence.
- When there is little to report, use the approved generic improvement message
  and its translations from the release-candidate prompt.

Validate a file with:

```sh
python3 .agents/skills/create-release-candidate/scripts/validate_release_notes.py \
  release-notes/X.Y.Z.json --version X.Y.Z
```
