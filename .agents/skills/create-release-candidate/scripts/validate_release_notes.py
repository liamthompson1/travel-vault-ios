#!/usr/bin/env python3
"""Validate a localized App Store release-notes document."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


REQUIRED_LOCALES = {"en-US", "de-DE", "es-ES"}
MAX_WHATS_NEW_LENGTH = 4_000


def validate(document: object, expected_version: str) -> dict[str, str]:
    if not isinstance(document, dict):
        raise ValueError("Release notes must be a JSON object")
    if document.get("version") != expected_version:
        raise ValueError(
            f"Expected version {expected_version}, found {document.get('version')!r}"
        )
    localizations = document.get("localizations")
    if not isinstance(localizations, dict):
        raise ValueError("localizations must be a JSON object")
    locales = set(localizations)
    if locales != REQUIRED_LOCALES:
        missing = sorted(REQUIRED_LOCALES - locales)
        unexpected = sorted(locales - REQUIRED_LOCALES)
        raise ValueError(
            f"Locale mismatch; missing={missing}, unexpected={unexpected}"
        )

    validated = {}
    for locale in sorted(REQUIRED_LOCALES):
        item = localizations[locale]
        if not isinstance(item, dict) or set(item) != {"whatsNew"}:
            raise ValueError(f"{locale} must contain only a whatsNew string")
        text = item["whatsNew"]
        if not isinstance(text, str) or not text.strip():
            raise ValueError(f"{locale} whatsNew must not be empty")
        if len(text) > MAX_WHATS_NEW_LENGTH:
            raise ValueError(
                f"{locale} whatsNew exceeds {MAX_WHATS_NEW_LENGTH} characters"
            )
        validated[locale] = text.strip()
    return validated


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", type=Path)
    parser.add_argument("--version", required=True)
    args = parser.parse_args()
    try:
        document = json.loads(args.path.read_text(encoding="utf-8"))
        values = validate(document, args.version)
    except (OSError, json.JSONDecodeError, ValueError) as error:
        print(str(error), file=sys.stderr)
        return 1
    print(json.dumps(values, ensure_ascii=False, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
