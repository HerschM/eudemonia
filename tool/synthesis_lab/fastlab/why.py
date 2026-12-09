"""why.py <question module> [quick] [key=value] -- for every thought with earlier thoughts of its marked subject: joined right, joined wrong, or started a note; and for thoughts that start a subject: right or joined wrongly"""
import importlib, sys, collections
from core import *
import pw
P = importlib.import_module(sys.argv[1]); S = sessions(); opts = dict(a.split("=", 1) for a in sys.argv[3:])
c = collections.Counter(); ex = collections.defaultdict(list)
for sid in quick_ids():
    s = S[sid]; notes, n, log = pw.run_session(s, P, opts)
    where = {}
    for i, x in enumerate(notes):
        for k in x["thoughts"]: where[k] = i
    seen = {}
    for t in s["thoughts"]:
        L = t["note"][0]; mine = where[t["n"]]
        first_in_note = notes[mine]["thoughts"][0] == t["n"]
        if L in seen:
            prior_notes = {where[k] for k in seen[L]}
            if mine in prior_notes: c["continues: joined right"] += 1
            elif first_in_note: c["continues: started a note (missed)"] += 1; ex["missed"].append((sid, t["n"]))
            else: c["continues: joined a wrong note"] += 1; ex["wrongjoin"].append((sid, t["n"]))
        else:
            if first_in_note: c["new subject: started a note"] += 1
            else: c["new subject: joined a wrong note"] += 1; ex["falsejoin"].append((sid, t["n"]))
        seen.setdefault(L, []).append(t["n"])
for k, v in sorted(c.items()): print("%-40s %d" % (k, v))
import json, os; json.dump(ex, open(os.path.join(OUT, "_fastlab_why_%s.json" % sys.argv[1]), "w"))
