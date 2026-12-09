"""pair.py <prompt module> [quick|tune] [key=value] -- accuracy of a same/other question on marked pairs (note so far, new thought)"""
import importlib, os, sys, time, json, collections
from core import *
P = importlib.import_module(sys.argv[1]); S = sessions()
which = sys.argv[2] if len(sys.argv) > 2 else "quick"
opts = dict(a.split("=", 1) for a in sys.argv[3:])
if which == "quick": ids = quick_ids()
else:
    held = set(json.load(open(CORPUS + "/split.json"))["held"]); ids = [i for i in S if i not in held and not i.startswith("str-")]
c = collections.Counter(); wrong = []; t0 = time.time()
for sid in ids:
    th = S[sid]["thoughts"]
    for i, t in enumerate(th):
        groups = {}
        for e in th[:i]: groups.setdefault(e["note"][0], []).append(e)
        for g, members in groups.items():
            same_label = any(m["note"] == t["note"] for m in members)
            either = (t["note"][0] == g) and not same_label
            if either: continue
            if t["at"] - members[0]["at"] >= 7200 or t["at"] - members[-1]["at"] > 2700: continue
            expect = "same" if same_label else "other"
            ans = P.ask(members, t, opts)
            c[(expect, ans)] += 1
            if ans != expect: wrong.append((sid, [m["n"] for m in members], t["n"], expect))
tp, fn, tn, fp = c[("same", "same")], c[("same", "other")], c[("other", "other")], c[("other", "same")]
print("%s %s: same right %d/%d = %.1f%%, other right %d/%d = %.1f%%, %.0f s" % (sys.argv[1], opts, tp, tp + fn, 100 * tp / max(1, tp + fn), tn, tn + fp, 100 * tn / max(1, tn + fp), time.time() - t0))
json.dump(wrong, open(os.path.join(OUT, "_fastlab_wrong_%s.json" % sys.argv[1]), "w"))
