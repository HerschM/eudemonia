"""judge.py make <out name> [quick|tune|<ids>] [chunk=35] -- writes out/<name>/_judge_in_<k>.json: every note of the run
with the thoughts it was written from, in chunks for readers (judges) who apply the rubric in JUDGE.md.
judge.py sum <out name> ... -- adds up the readers' files out/<name>/_judge_out_<k>.json."""
import json, glob, os, sys, collections
from core import *

LISTS = ("lost", "changed", "added", "tasks_missed", "tasks_wrong", "uncorrected", "grammar", "twice")

def make(name, which="quick", chunk=35):
    S = sessions(); held = set(json.load(open(CORPUS + "/split.json"))["held"])
    ids = quick_ids() if which == "quick" else [i for i in S if i not in held] if which == "tune" else which.split(",")
    items = []
    for sid in ids:
        p = os.path.join(OUT, name, sid + ".json")
        if sid in held or not os.path.exists(p): continue
        th = {t["n"]: t["text"] for t in S[sid]["thoughts"]}
        for n in json.load(open(p))["notes"]:
            items.append({"item": len(items) + 1, "session": sid, "folder": n.get("folder"), "thoughts": [th[k] for k in n["thoughts"]], "note": n["text"]})
    for old in glob.glob(os.path.join(OUT, name, "_judge_in_*.json")): os.remove(old)
    k = 0
    for i in range(0, len(items), chunk):
        k += 1; json.dump(items[i:i + chunk], open(os.path.join(OUT, name, "_judge_in_%d.json" % k), "w"), ensure_ascii=False, indent=1)
    print(name, len(items), "notes in", k, "files")

def summary(name):
    rows = []
    for f in sorted(glob.glob(os.path.join(OUT, name, "_judge_out_*.json"))): rows += json.load(open(f))
    if not rows: return "%-16s no judged notes" % name
    c = collections.Counter(); notes = collections.Counter()
    for r in rows:
        for k in LISTS:
            c[k] += len(r.get(k) or []); notes[k] += bool(r.get(k))
        c["title_bad"] += r.get("title") == "bad"; c[r.get("verdict", "?")] += 1
    n = len(rows)
    return ("%-16s %d notes | great %d (%.0f%%), ok %d, bad %d | " % (name, n, c["great"], 100.0 * c["great"] / n, c["ok"], c["bad"])
            + ", ".join("%s %d in %d notes" % (k, c[k], notes[k]) for k in LISTS) + ", title bad %d" % c["title_bad"])

if __name__ == "__main__":
    if sys.argv[1] == "make":
        opts = dict(a.split("=", 1) for a in sys.argv[4:])
        make(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "quick", int(opts.get("chunk", 35)))
    else:
        for n in sys.argv[2:]: print(summary(n))
