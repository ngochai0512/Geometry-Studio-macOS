#!/usr/bin/env python3
"""Verifies that every programmatic localized string is in the catalog.

App sources declare copy with `String(localized:)`, both in `Strings.swift`
and in the model's user-facing titles. Xcode's String Catalog editor rescans
the project when it opens or saves the catalog and only sees SwiftUI
literals, so those programmatic entries disappear unless they carry
`"extractionState": "manual"`. SwiftUI-literal entries carry it too: the
editor's rescan marks extracted entries it does not find as stale, losing
their translations. This check fails when a programmatic key is missing or
editable, when any catalog entry has no Vietnamese translation, or when an
entry has no source reference at all (which Xcode reports as "References to
this key could not be found in source code"); `--fix` restores missing or
editable entries without touching anything else, preserving the file's Xcode
formatting. Translations are never invented by the fixer, and entries with no
source reference must be deleted or re-referenced by hand.

It also fails when model, controller or service code assigns a raw string
literal to a user-facing message channel (`statusMessage = ...`, a `.refused(...)`
measurement refusal, or a `message:`/`message =` argument in the script model
files), or when a View helper returns a raw multi-word string literal. Such a
literal never reaches the catalog, so it stays English for Vietnamese users
even though the catalog check passes. Route the copy through `Strings` or
`String(localized:)` instead.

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
FORMAT_SPECIFIER = re.compile(r"%(?:\d+\$)?[-+0-9.#]*l?[dDuUxXoOfeEgGcCsSpaA@]")
PLACEHOLDER = "\ue000"
EMPTY_ENTRY = re.compile(r'(?m)^([ ]*)"((?:[^"\\]|\\.)*)" : \{\}(,?)$')
LOCALIZED_LITERAL = re.compile(r'String\(localized:\s*"(?:[^"\\]|\\.)*"')
SWIFT_LITERAL = re.compile(r'"(?:[^"\\]|\\.)*"')
STATUS_ASSIGNMENT = re.compile(r"statusMessage\s*=")
REFUSED_CALL = re.compile(r"\.refused\(")
SCRIPT_MESSAGE = re.compile(r"\bmessage\s*[:=]")
VIEW_RETURN = re.compile(r"\breturn\s+\"")


def swift_files(source):
    """Returns every Swift file under a directory, or the file itself."""
    return sorted(source.rglob("*.swift")) if source.is_dir() else [source]


def read_keys(source):
    """Returns the distinct literal keys passed to `String(localized:)` in a
    file or in every Swift file under a directory."""
    keys = set()
    for path in swift_files(source):
        for raw in LITERAL.findall(path.read_text(encoding="utf-8")):
            keys.add(raw.replace('\\"', '"').replace("\\\\", "\\"))
    return sorted(keys)


def strip_interpolations(text):
    """Returns `text` with every `\\( … )` interpolation, including nested
    parentheses, replaced by one placeholder character."""
    out = []
    index = 0
    while index < len(text):
        if text[index:index + 2] == "\\(":
            depth = 1
            index += 2
            while index < len(text) and depth > 0:
                if text[index] == "(":
                    depth += 1
                elif text[index] == ")":
                    depth -= 1
                index += 1
            out.append(PLACEHOLDER)
        else:
            out.append(text[index])
            index += 1
    return "".join(out)


def normalized_format(text):
    """Returns `text` with printf-style format specifiers replaced by the
    placeholder, so `%lld items` and `\\(count) items` compare equal."""
    return FORMAT_SPECIFIER.sub(PLACEHOLDER, text)


def read_literal_forms(source):
    """Returns every string-literal content in the source under `source` with
    interpolations written as the placeholder, and separately just the forms
    that contain an interpolation."""
    plain = set()
    interpolated = set()
    for path in swift_files(source):
        for raw in STRING_LITERAL.findall(path.read_text(encoding="utf-8")):
            content = raw.replace('\\"', '"').replace("\\\\", "\\")
            stripped = strip_interpolations(content)
            plain.add(stripped)
            if PLACEHOLDER in stripped:
                interpolated.add(stripped)
    return plain, interpolated


def raw_user_facing_literals(source):
    """Returns `(path, line number, line)` for every raw string literal
    assigned to a user-facing message channel or returned by a View helper in
    the source under `source`. Localized `String(localized:)` literals, empty
    strings, SF Symbol names and strings that only join interpolations are
    allowed."""
    problems = []
    for path in swift_files(source):
        in_view = "View" in path.parts
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            is_script = path.name.startswith("Script")
            is_view_return = in_view and bool(VIEW_RETURN.search(line))
            if not (
                STATUS_ASSIGNMENT.search(line)
                or REFUSED_CALL.search(line)
                or (is_script and SCRIPT_MESSAGE.search(line))
                or is_view_return
            ):
                continue
            # Drop localized literals; any remaining literal with words of its
            # own is raw copy that never reaches the String Catalog. A literal
            # that only joins interpolations (such as " · ") is allowed. View
            # returns need at least two words, so single-token SF Symbol names
            # pass.
            remainder = LOCALIZED_LITERAL.sub("", line)
            for match in SWIFT_LITERAL.findall(remainder):
                stripped = strip_interpolations(match)
                if not re.search(r"[A-Za-z]", stripped):
                    continue
                if is_view_return and not re.search(r"[A-Za-z]\s+[A-Za-z]", stripped):
                    continue
                try:
                    shown = path.relative_to(ROOT)
                except ValueError:
                    shown = path
                problems.append((shown, number, line.strip()))
                break
    return problems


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
        literals, interpolated = read_literal_forms(args.source)
        raw = raw_user_facing_literals(args.source)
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
    # Every entry the catalog ships must carry a Vietnamese translation, so a
    # new English-only string cannot slip into the localized interface.
    untranslated = sorted(
        key
        for key, entry in strings.items()
        if not entry.get("localizations", {})
        .get("vi", {})
        .get("stringUnit", {})
        .get("value", "")
        .strip()
    )

    # Entries Xcode would flag as having no source reference: neither a
    # `String(localized:)` key nor matched by any literal in source, treating
    # format specifiers and SwiftUI interpolations as the same placeholder.
    unreferenced = sorted(
        key
        for key in strings
        if key not in keys
        and strip_interpolations(key) not in literals
        and not (
            PLACEHOLDER in normalized_format(key)
            and normalized_format(key) in interpolated
        )
    )

    for key in missing:
        print(f"missing from catalog: {key}")
    for key in editable:
        print(f"not marked manual: {key}")
    for key in untranslated:
        print(f"missing Vietnamese translation: {key}")
    for key in unreferenced:
        print(f"no source reference: {key}")
    for path, number, text in raw:
        print(f"raw user-facing literal: {path}:{number}: {text}")

    if not missing and not editable and not untranslated and not unreferenced and not raw:
        print(
            f"string catalog: {len(strings)} entries, "
            f"{len(keys)} programmatic keys covered, all translated, all referenced"
        )
        return 0

    if args.fix and (missing or editable):
        for key in missing:
            strings[key] = {"extractionState": "manual"}
        for key in editable:
            strings[key]["extractionState"] = "manual"
        write_catalog(args.catalog, catalog)
        print(f"restored {len(missing) + len(editable)} entries in {args.catalog}")

    if unreferenced:
        print(
            f"{len(unreferenced)} entries have no source reference in {args.catalog}; "
            "delete them or restore the source reference that used them",
            file=sys.stderr,
        )
    if untranslated:
        print(
            f"{len(untranslated)} entries need a Vietnamese translation in {args.catalog}",
            file=sys.stderr,
        )
    if raw:
        print(
            f"{len(raw)} raw user-facing literals bypass the string catalog; "
            "route them through Strings or String(localized:)",
            file=sys.stderr,
        )
    failed = bool(untranslated or unreferenced or raw)
    if not args.fix and (missing or editable):
        print("Run with --fix to restore the entries.", file=sys.stderr)
        failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
