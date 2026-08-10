#!/usr/bin/env python3
"""Validate and update MARKETING_VERSION in Countdown.xcodeproj."""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path


SEMVER_PATTERN = re.compile(r"^(?:v)?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$")
SETTING_PATTERN = re.compile(
    r"(?m)^(?P<prefix>\s*MARKETING_VERSION = )"
    r"(?P<version>\d+\.\d+\.\d+)"
    r"(?P<suffix>;)$"
)


def parse_version(value: str) -> tuple[int, int, int]:
    match = SEMVER_PATTERN.fullmatch(value.strip())
    if match is None:
        raise ValueError(f"invalid semantic version: {value!r}")
    return tuple(int(component) for component in match.groups())


def format_version(version: tuple[int, int, int]) -> str:
    return ".".join(str(component) for component in version)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", help="Requested X.Y.Z or vX.Y.Z version")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument(
        "--project-file",
        type=Path,
        default=Path("Countdown.xcodeproj/project.pbxproj"),
    )
    arguments = parser.parse_args()

    try:
        contents = arguments.project_file.read_text(encoding="utf-8")
    except OSError as error:
        print(f"error: cannot read {arguments.project_file}: {error}", file=sys.stderr)
        return 1

    matches = list(SETTING_PATTERN.finditer(contents))
    if not matches:
        print("error: no MARKETING_VERSION settings found", file=sys.stderr)
        return 1

    current_values = {match.group("version") for match in matches}
    if len(current_values) != 1:
        values = ", ".join(sorted(current_values))
        print(f"error: inconsistent MARKETING_VERSION values: {values}", file=sys.stderr)
        return 1

    current_text = current_values.pop()
    current = parse_version(current_text)

    try:
        if arguments.version is None:
            requested = (current[0], current[1], current[2] + 1)
        else:
            requested = parse_version(arguments.version)
    except ValueError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1

    if requested <= current:
        print(
            "error: requested version must be greater than " + format_version(current),
            file=sys.stderr,
        )
        return 1

    next_text = format_version(requested)
    print(f"CURRENT_VERSION={current_text}")
    print(f"NEXT_VERSION={next_text}")
    print(f"UPDATED_SETTINGS={len(matches)}")

    if arguments.dry_run:
        return 0

    updated, replacement_count = SETTING_PATTERN.subn(
        lambda match: f"{match.group('prefix')}{next_text}{match.group('suffix')}",
        contents,
    )
    if replacement_count != len(matches):
        print("error: not all version settings were updated", file=sys.stderr)
        return 1

    arguments.project_file.write_text(updated, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
