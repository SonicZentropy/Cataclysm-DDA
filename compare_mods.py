#!/usr/bin/env python3
"""Stage 1 mod comparison: ID and name collision inventory.

Compares the JSON content of a set of mods against each other only (no core
``data/json`` is included).  It reports these categories:

  * ``duplicate_definition_within_mod``
        The same ``(type, id)`` is fully (re)defined more than once inside a
        single mod.  The engine rejects these
        (``mod_tracker::check_duplicate_entries``), so they are almost always
        bugs.

  * ``multiple_overrides_within_mod``
        The same ``(type, id)`` is *modified* more than once inside a single
        mod using the ``{ "id": X, "copy-from": X }`` override pattern.  These
        are legal and usually intentional, but are listed because multiple
        overrides of one id are easy to lose track of.

  * ``id_collision_across_mods``
        The same ``(type, id)`` is defined by two or more of the compared mods.
        This is the primary "these mods do the same thing" signal.  Each mod's
        entry is tagged ``define`` or ``override`` (``copy-from`` equal to the
        id) so that a genuine duplicate definition is easy to spot.

  * ``name_collision_across_mods``
        Objects of the same ``type`` share a display ``name`` (after stripping
        color tags) across two or more mods, even though their ids differ.
        ``copy-from`` is *not* used as a matching criterion; it is only
        reported for context.

Identity rules:
  * ``(type, id)`` is only used when the object has *both* keys.
  * ``type`` and ``id`` may both be lists; each id becomes a separate key.
  * ``name`` may be a string or a ``{ "str" / "str_sp" / "str_pl" }`` object.

Usage:
    py compare_mods.py
    py compare_mods.py --mods path/to/A path/to/B --format both --out report

Output is written as both JSON and CSV by default.
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import re
import sys
from collections import defaultdict

SCRIPT_DIR = os.path.abspath(os.path.dirname(__file__))

DEFAULT_MODS = [
    os.path.join(SCRIPT_DIR, "mods", "BringOutYourDead"),
    os.path.join(SCRIPT_DIR, "mods", "Carcosas-Tweaks-BOYD"),
    os.path.join(SCRIPT_DIR, "mods", "FuturismCataclysmLegacy"),
]

COLOR_TAG_RE = re.compile(r"<[^>]*>")


def mod_label(mod_dir: str) -> str:
    """Return a stable short label for a mod directory.

    Prefers the MOD_INFO id so that folder names that differ from the mod id
    are still unambiguous in the report.
    """
    modinfo = os.path.join(mod_dir, "modinfo.json")
    if os.path.isfile(modinfo):
        try:
            with open(modinfo, "r", encoding="utf-8-sig") as fh:
                data = json.load(fh)
            if isinstance(data, dict):
                data = [data]
            for obj in data:
                if isinstance(obj, dict) and obj.get("type") == "MOD_INFO":
                    if obj.get("id"):
                        return str(obj["id"])
        except (OSError, ValueError):
            pass
    return os.path.basename(os.path.normpath(mod_dir))


def as_list(value):
    """Normalize a possibly-list JSON value to a list of strings."""
    if value is None:
        return []
    if isinstance(value, list):
        return [str(v) for v in value if v is not None]
    return [str(value)]


def type_key(obj):
    """Return a normalized type string, or None if the object has no type."""
    if "type" not in obj:
        return None
    return "+".join(as_list(obj.get("type"))) or None


def name_key(obj):
    """Return (display_name, match_key) for an object, or (None, None).

    The match key strips color tags and casefolds so that purely cosmetic
    markup differences do not hide a collision.
    """
    if "name" not in obj:
        return None, None
    raw = obj.get("name")
    if isinstance(raw, dict):
        raw = raw.get("str_sp") or raw.get("str") or raw.get("str_pl")
    if raw is None:
        return None, None
    if isinstance(raw, list):
        raw = " ".join(str(v) for v in raw)
    display = str(raw)
    match = COLOR_TAG_RE.sub("", display).strip().casefold()
    if not match:
        return None, None
    return display, match


def iter_json_files(mod_dir):
    for dirpath, _dirnames, filenames in os.walk(mod_dir):
        for filename in filenames:
            if filename.endswith(".json"):
                yield os.path.join(dirpath, filename)


def collect(mod_dir):
    """Return (defs, dup_defs, dup_overrides, name_defs, parse_errors).

    defs            every object carrying a (type, id).
    dup_defs        (type, id, [paths]) appearing twice or more in this mod
                    where at least one entry is a full definition.
    dup_overrides   (type, id, [paths]) appearing twice or more where every
                    entry is a self ``copy-from`` override.
    name_defs       every object carrying a (type, name).
    parse_errors    (relative path, message) for files that failed to parse.
    """
    defs = []
    name_defs = []
    parse_errors = []
    seen = defaultdict(list)

    for path in iter_json_files(mod_dir):
        rel = os.path.relpath(path, mod_dir)
        try:
            with open(path, "r", encoding="utf-8-sig") as fh:
                data = json.load(fh)
        except (OSError, ValueError) as err:
            parse_errors.append((rel, str(err)))
            continue

        if isinstance(data, dict):
            data = [data]
        if not isinstance(data, list):
            parse_errors.append((rel, "top level is not a list or object"))
            continue

        for obj in data:
            if not isinstance(obj, dict):
                continue
            otype = type_key(obj)
            if otype is None:
                continue

            copy_from = as_list(obj.get("copy-from"))
            for oid in as_list(obj.get("id")):
                is_override = oid in copy_from
                defs.append(
                    {
                        "type": otype,
                        "id": oid,
                        "path": rel,
                        "override": is_override,
                        "copy_from": obj.get("copy-from"),
                    }
                )
                seen[(otype, oid)].append((rel, is_override))

            display, match = name_key(obj)
            if display is not None:
                name_defs.append(
                    {
                        "type": otype,
                        "id": as_list(obj.get("id")),
                        "name": display,
                        "match": match,
                        "copy_from": obj.get("copy-from"),
                        "path": rel,
                    }
                )

    dup_defs = []
    dup_overrides = []
    for (otype, oid), entries in sorted(seen.items()):
        if len(entries) < 2:
            continue
        paths = sorted(p for p, _ in entries)
        if all(is_override for _, is_override in entries):
            dup_overrides.append((otype, oid, paths))
        else:
            dup_defs.append((otype, oid, paths))

    return defs, dup_defs, dup_overrides, name_defs, parse_errors


def find_id_collisions(per_mod_defs):
    """Group definitions by (type, id) across mods."""
    groups = defaultdict(list)
    for label, defs in per_mod_defs.items():
        for d in defs:
            groups[(d["type"], d["id"])].append((label, d))
    collisions = []
    for (otype, oid), entries in sorted(groups.items()):
        mods = sorted({label for label, _ in entries})
        if len(mods) < 2:
            continue
        kinds = sorted(
            f"{label}:{'override' if d['override'] else 'define'}"
            for label, d in entries
        )
        collisions.append(
            {
                "type": otype,
                "id": oid,
                "mods": mods,
                "kinds": kinds,
                "files": sorted(f"{label}/{d['path']}" for label, d in entries),
            }
        )
    return collisions


def find_name_collisions(per_mod_name_defs):
    """Group named objects by (type, normalized name) across mods."""
    groups = defaultdict(list)
    for label, entries in per_mod_name_defs.items():
        for entry in entries:
            groups[(entry["type"], entry["match"])].append((label, entry))
    collisions = []
    for (otype, match), entries in sorted(groups.items()):
        mods = sorted({label for label, _ in entries})
        if len(mods) < 2:
            continue
        ids = sorted({i for _, e in entries for i in e["id"]})
        # A single shared id is already covered by the id-collision section;
        # this section exists to surface renamed near-duplicates.
        if len(ids) < 2:
            continue
        names = sorted({e["name"] for _, e in entries})
        copy_froms = sorted(
            {str(e["copy_from"]) for _, e in entries if e["copy_from"] is not None}
        )
        collisions.append(
            {
                "type": otype,
                "match_name": match,
                "names": names,
                "ids": ids,
                "mods": mods,
                "copy_froms": copy_froms,
                "files": sorted(f"{label}/{e['path']}" for label, e in entries),
            }
        )
    return collisions


def write_json(report, out_path):
    with open(out_path, "w", encoding="utf-8") as fh:
        json.dump(report, fh, indent=2, ensure_ascii=False)
        fh.write("\n")


def write_csv(report, out_path):
    with open(out_path, "w", encoding="utf-8", newline="") as fh:
        writer = csv.writer(fh)
        writer.writerow(
            ["category", "type", "id", "name", "mods", "files", "copy_froms"]
        )

        for row in report["duplicate_definition_within_mod"]:
            writer.writerow(
                [
                    "duplicate_definition_within_mod",
                    row["type"],
                    row["id"],
                    "",
                    row["mod"],
                    "; ".join(row["files"]),
                    "",
                ]
            )

        for row in report["multiple_overrides_within_mod"]:
            writer.writerow(
                [
                    "multiple_overrides_within_mod",
                    row["type"],
                    row["id"],
                    "",
                    row["mod"],
                    "; ".join(row["files"]),
                    "",
                ]
            )

        for row in report["id_collision_across_mods"]:
            writer.writerow(
                [
                    "id_collision_across_mods",
                    row["type"],
                    row["id"],
                    "",
                    "; ".join(row["kinds"]),
                    "; ".join(row["files"]),
                    "",
                ]
            )

        for row in report["name_collision_across_mods"]:
            writer.writerow(
                [
                    "name_collision_across_mods",
                    row["type"],
                    "; ".join(row["ids"]),
                    " | ".join(row["names"]),
                    "; ".join(row["mods"]),
                    "; ".join(row["files"]),
                    "; ".join(row["copy_froms"]),
                ]
            )


def main(argv=None):
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "--mods",
        nargs="+",
        default=DEFAULT_MODS,
        help="mod directories to compare (defaults to the three configured mods)",
    )
    parser.add_argument(
        "--format",
        choices=["json", "csv", "both"],
        default="both",
        help="output format (default: both)",
    )
    parser.add_argument(
        "--out",
        default=os.path.join(SCRIPT_DIR, "mod_compare_report"),
        help="output path prefix; extensions are added automatically",
    )
    args = parser.parse_args(argv)

    missing = [m for m in args.mods if not os.path.isdir(m)]
    if missing:
        for m in missing:
            print(f"error: not a directory: {m}", file=sys.stderr)
        return 1

    per_mod_defs = {}
    per_mod_names = {}
    all_parse_errors = {}
    within_mod_defs = []
    within_mod_overrides = []

    for mod_dir in args.mods:
        label = mod_label(mod_dir)
        defs, dup_defs, dup_overrides, name_defs, errors = collect(mod_dir)
        per_mod_defs[label] = defs
        per_mod_names[label] = name_defs
        if errors:
            all_parse_errors[label] = errors
        for otype, oid, paths in dup_defs:
            within_mod_defs.append(
                {
                    "mod": label,
                    "type": otype,
                    "id": oid,
                    "files": sorted(f"{label}/{p}" for p in paths),
                }
            )
        for otype, oid, paths in dup_overrides:
            within_mod_overrides.append(
                {
                    "mod": label,
                    "type": otype,
                    "id": oid,
                    "files": sorted(f"{label}/{p}" for p in paths),
                }
            )
        print(
            f"{label:<24} {len(defs):>6} keyed objects   "
            f"{len(name_defs):>6} named objects   "
            f"{len(dup_defs):>3} intra-mod redef   "
            f"{len(dup_overrides):>3} intra-mod overrides"
        )

    id_collisions = find_id_collisions(per_mod_defs)
    name_collisions = find_name_collisions(per_mod_names)

    report = {
        "mods": {mod_label(m): m for m in args.mods},
        "duplicate_definition_within_mod": within_mod_defs,
        "multiple_overrides_within_mod": within_mod_overrides,
        "id_collision_across_mods": id_collisions,
        "name_collision_across_mods": name_collisions,
        "parse_errors": all_parse_errors,
    }

    if args.format in ("json", "both"):
        write_json(report, args.out + ".json")
    if args.format in ("csv", "both"):
        write_csv(report, args.out + ".csv")

    print()
    print(f"duplicate definitions within a mod : {len(within_mod_defs)}")
    print(f"multiple overrides within a mod    : {len(within_mod_overrides)}")
    print(f"(type, id) collisions              : {len(id_collisions)}")
    print(f"(type, name) collisions            : {len(name_collisions)}")
    if all_parse_errors:
        total = sum(len(v) for v in all_parse_errors.values())
        print(f"files that failed to parse         : {total}")
    if args.format in ("json", "both"):
        print(f"wrote {args.out}.json")
    if args.format in ("csv", "both"):
        print(f"wrote {args.out}.csv")
    return 0


if __name__ == "__main__":
    sys.exit(main())
