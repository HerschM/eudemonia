"""roc.py <question module> [quick|tune] -- P(same) of every marked pair; accuracy at several thresholds"""
import importlib, os, sys, json, math, time
from core import *
P = importlib.import_module(sys.argv[1]); S = sessions()
which = sys.argv[2] if len(sys.argv) > 2 else "quick"
if which == "quick": ids = quick_ids()
else:
    held = set(json.load(open(CORPUS + "/split.json"))["held"]); ids = [i for i in S if i not in held and not i.startswith("str-")]
def p_same(members, t):
    note = cut(" ".join(m["text"] for m in members), 60)
    user = "Note: %s\nNew thought: %s\nAnswer:" % (note, cut(t["text"], 150))
    _, pr = gen(wrap(P.SYSTEM, user), n=1, probs=10)
    ps = po = 0.0
    for x in pr[0].get("top_logprobs", []):
        tok = x["token"].strip().lower()
        if tok.startswith("same"): ps += math.exp(x["logprob"])
        elif tok.startswith("other"): po += math.exp(x["logprob"])
    return ps / (ps + po) if ps + po > 0 else 0.5
rows = []; t0 = time.time()
for sid in ids:
    th = S[sid]["thoughts"]
    for i, t in enumerate(th):
        groups = {}
        for e in th[:i]: groups.setdefault(e["note"][0], []).append(e)
        for g, members in groups.items():
            same_label = any(m["note"] == t["note"] for m in members)
            if t["note"][0] == g and not same_label: continue
            if t["at"] - members[0]["at"] >= 7200 or t["at"] - members[-1]["at"] > 2700: continue
            rows.append((sid, t["n"], g, same_label, p_same(members, t)))
json.dump(rows, open(os.path.join(OUT, "_fastlab_roc_%s_%s.json" % (sys.argv[1], which)), "w"))
pos = [r[4] for r in rows if r[3]]; neg = [r[4] for r in rows if not r[3]]
print("%d same pairs, %d other pairs, %.0f s" % (len(pos), len(neg), time.time() - t0))
for th_ in (0.02, 0.05, 0.1, 0.2, 0.3, 0.5, 0.7, 0.9):
    print("  threshold %.2f: same right %.1f%%, other right %.1f%%" % (th_, 100 * sum(p >= th_ for p in pos) / len(pos), 100 * sum(p < th_ for p in neg) / len(neg)))
conf = sum(1 for p in pos if p < 0.05) + sum(1 for p in neg if p > 0.95)
print("  confident mistakes (beyond 0.05/0.95): %d of %d" % (conf, len(rows)))
