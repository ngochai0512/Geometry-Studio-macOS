#!/usr/bin/env python3
"""Verifies that every programmatic localized string is in the catalog.

`Strings.swift` declares copy with `String(localized:)`. Xcode's String
Catalog editor rescans the project when it opens or saves the catalog and
only sees SwiftUI literals, so those programmatic entries disappear unless
they carry `"extractionState": "manual"`. This check fails when one is
missing or editable, and `--fix` restores them without touching anything
else, preserving the file's Xcode formatting.

Exit status: 0 when covered, 1 when the catalog differs, 2 on unreadable
input.

Usage: python3 Scripts/check-strings.py [--fix]
"""

import argparse
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CATALOG = ROOT / "App" / "Localizable.xcstrings"
SOURCE = ROOT / "GeometryStudio" / "App" / "Strings.swift"
LITERAL = re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"')
EMPTY_ENTRY = re.compile(r'(?m)^([ ]*)"((?:[^"\\]|\\.)*)" : \{\}(,?)$')


def read_keys(path):
    """Returns the distinct literal keys passed to String(localized:)."""
    return sorted(set(LITERAL.findall(path.read_text(encoding="utf-8"))))


def load_catalog(path):
    """Reads the catalog and refuses duplicate keys, which JSON allows."""
    def unique_pairs(items):
        entries = {}
        for key, value in items:
            if key in entries:
                raise ValueError(f"duplicate key {key!r}")
            entries[key] = value
        return entries

    return json.loads(
        path.read_text(encoding="utf-8"),
        object_pairs_hook=unique_pairs,
    )


def write_catalog(path, catalog):
    """Writes the catalog in the format Xcode uses, empty entries included."""
    text = json.dumps(
        catalog,
        indent=2,
        sort_keys=False,
        separators=(",", " : "),
        ensure_ascii=False,
    )
    text = EMPTY_ENTRY.sub(
        lambda match: (
            f'{match.group(1)}"{match.group(2)}" : {{'
            f"\n\n{match.group(1)}}}{match.group(3)}"
        ),
        text,
    )
    path.write_text(text, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--fix",
        action="store_true",
        help="add missing entries and mark them manual",
    )
    parser.add_argument("--catalog", type=pathlib.Path, default=CATALOG)
    parser.add_argument("--source", type=pathlib.Path, default=SOURCE)
    args = parser.parse_args()

    # Read both inputs, failing loudly rather than passing on a broken scan.
    try:
        catalog = load_catalog(args.catalog)
        keys = read_keys(args.source)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2

    strings = catalog.get("strings")
    if not isinstance(strings, dict):
        print(f"error: {args.catalog} has no strings object", file=sys.stderr)
        return 2
    if not keys:
        print(f"error: no String(localized:) literals in {args.source}", file=sys.stderr)
        return 2

    missing = [key for key in keys if key not in strings]
    editable = [
        key
        for key in keys
        if key in strings and strings[key].get("extractionState") != "manual"
    ]

    # Report manual entries the source no longer declares, but keep them:
    # they may be deliberate or about to be translated.
    manual = {
        key
        for key, entry in strings.items()
        if entry.get("extractionState") == "manual"
    }
    stale = sorted(manual - set(keys))

    for key in missing:
        print(f"missing from catalog: {key}")
    for key in editable:
        print(f"not marked manual: {key}")
    if stale:
        print(f"note: {len(stale)} manual entries have no String(localized:) literal")

    if not missing and not editable:
        print(
            f"string catalog: {len(strings)} entries, "
            f"{len(keys)} programmatic keys covered"
        )
        return 0

    if not args.fix:
        print("Run with --fix to restore the entries.", file=sys.stderr)
        return 1

    for key in missing:
        strings[key] = {"extractionState": "manual"}
    for key in editable:
        strings[key]["extractionState"] = "manual"
    write_catalog(args.catalog, catalog)
    print(f"restored {len(missing) + len(editable)} entries in {args.catalog}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
