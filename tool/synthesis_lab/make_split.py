#!/usr/bin/env python3
"""Writes corpus/split.json: the sessions held back for the final validation.

    python3 tool/synthesis_lab/make_split.py [--corpus DIR] [--force]

Per group the ids are sorted by the SHA-1 of "140:<id>" and the first round(0.3 * n) are held back
(at least one when the group has 3 or more sessions). The choice depends only on the ids, so it is
the same on every run and does not move when sessions are added to other groups. Refuses to
overwrite an existing split.json unless --force is given.
"""
import argparse
import hashlib
import json
import os
import sys

import lint

SEED = 140
HELD_SHARE = 0.3


def held_for_group(ids):
    """The ids of one group that are held back."""
    count = round(HELD_SHARE * len(ids))
    if len(ids) >= 3:
        count = max(count, 1)
    ordered = sorted(ids, key=lambda i: hashlib.sha1(("%d:%s" % (SEED, i)).encode()).hexdigest())
    return ordered[:count]


def compute_split(groups):
    """`groups` maps a group name to its list of ids. Returns the content of split.json."""
    held = []
    for ids in groups.values():
        held.extend(held_for_group(ids))
    return {"seed": SEED, "held": sorted(held)}


def main(argv=None):
    ap = argparse.ArgumentParser(description="Writes corpus/split.json.")
    ap.add_argument("--corpus", default=lint.DEFAULT_CORPUS)
    ap.add_argument("--force", action="store_true", help="overwrite an existing split.json")
    args = ap.parse_args(argv)
    target = os.path.join(args.corpus, "split.json")
    if os.path.exists(target) and not args.force:
        print("error: %s exists; use --force to overwrite it" % target, file=sys.stderr)
        return 1
    groups, seen = {}, set()
    for path in lint.session_files(args.corpus):
        items, problems = lint.read_file(path)
        if items is None:
            print("error: %s: %s" % (path, "; ".join(problems)), file=sys.stderr)
            return 1
        for item in items:
            if not (isinstance(item, dict) and isinstance(item.get("id"), str)
                    and isinstance(item.get("group"), str)):
                print("error: %s holds a session without a text id and group" % path,
                      file=sys.stderr)
                return 1
            if item["id"] in seen:
                print("error: id %s occurs twice" % item["id"], file=sys.stderr)
                return 1
            seen.add(item["id"])
            groups.setdefault(item["group"], []).append(item["id"])
    split = compute_split(groups)
    with open(target, "w", encoding="utf-8") as f:
        json.dump(split, f, indent=2)
        f.write("\n")
    held = set(split["held"])
    for group in sorted(groups):
        print("%-16s %3d held of %3d" % (group, sum(1 for i in groups[group] if i in held),
                                          len(groups[group])))
    print("%-16s %3d held of %3d  -> %s" % ("total", len(held), len(seen), target))
    return 0


if __name__ == "__main__":
    sys.exit(main())
