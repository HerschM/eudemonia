"""show.py <out name> [ids] -- notes formed against the marked letters; only sessions with an error unless ids given"""
import json, sys, os
from core import *
S = sessions(); name = sys.argv[1]
ids = sys.argv[2].split(",") if len(sys.argv) > 2 else None
full = len(sys.argv) > 3
for sid in (ids or quick_ids()):
    p = os.path.join(OUT, name, sid + ".json")
    if not os.path.exists(p): continue
    r = json.load(open(p)); s = S[sid]; lab = {t["n"]: t["note"] for t in s["thoughts"]}
    bad = any(len({lab[k][0] for k in n["thoughts"]}) > 1 for n in r["notes"])
    where = {}
    for i, n in enumerate(r["notes"]):
        for k in n["thoughts"]: where.setdefault(lab[k], set()).add(i)
    split = any(len(v) > 1 for v in where.values())
    if ids is None and not bad and not split: continue
    print(sid, "MIXED" if bad else "", "SPLIT" if split else "")
    for n in r["notes"]:
        print("    %-40s %s" % (n.get("name", "")[:40], " ".join("%d%s" % (k, lab[k]) for k in n["thoughts"])))
    if full:
        for t in s["thoughts"]: print("      %d [%s] %s" % (t["n"], t["note"], t["text"][:230]))
