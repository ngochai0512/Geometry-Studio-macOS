#!/usr/bin/env python3
"""Verifies that every programmatic localized string is in the catalog.

App sources declare copy with `String(localized:)`, both in `Strings.swift`
and in the model's user-facing titles. Xcode's String Catalog editor rescans
the project when it opens or saves the catalog and only sees SwiftUI
literals, so those programmatic entries disappear unless they carry
`"extractionState": "manual"`. SwiftUI-literal entries carry it too: the
editor's rescan marks extracted entries it does not find as stale, losing
their translations. This check fails when a programmatic key is missing or
editable, and `--fix` restores them without touching anything else,
preserving the file's Xcode formatting.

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
SOURCE = ROOT / "GeometryStudio"
LITERAL = re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"')
STRING_LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')
INTERPOLATION = re.compile(r"\\\(.*?\)")
EMPTY_ENTRY = re.compile(r'(?m)^([ ]*)"((?:[^"\\]|\\.)*)" : \{\}(,?)$')


def swift_files(source):
    """Returns every Swift file under a directory, or the file itself."""
    return sorted(source.rglob("*.swift")) if source.is_dir() else [source]


def read_keys(source):
    """Returns the distinct literal keys passed to `String(localized:)` in a
    file or in every Swift file under a directory."""
    keys = set()
    for path in swift_files(source):
        keys.update(LITERAL.findall(path.read_text(encoding="utf-8")))
    return sorted(keys)


def read_literals(source):
    """Returns every string-literal content in the source under `source`,
    with interpolations written as `%@`, the catalog spelling."""
    literals = set()
    for path in swift_files(source):
        for raw in STRING_LITERAL.findall(path.read_text(encoding="utf-8")):
            content = INTERPOLATION.sub("%@", raw)
            content = content.replace('\\"', '"').replace("\\\\", "\\")
            literals.add(content)
    return literals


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
        literals = read_literals(args.source)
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
    # they may be deliberate or about to be translated. SwiftUI-literal
    # entries are manual too, so a key quoted anywhere in source counts as
    # declared even when it is not passed to `String(localized:)`.
    manual = {
        key
        for key, entry in strings.items()
        if entry.get("extractionState") == "manual"
    }

    stale = sorted(manual - set(keys) - literals)

    for key in missing:
        print(f"missing from catalog: {key}")
    for key in editable:
        print(f"not marked manual: {key}")
    if stale:
        print(f"note: {len(stale)} manual entries have no literal in source")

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
