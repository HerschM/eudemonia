"""The choose-by-name variant in Python, for quick prompt trials. Usage: subj.py <out name> <prompt module> [ids|quick|tune] [key=value ...]"""
import importlib, sys, time, json
from core import *

def can_join(note, at):
    return at - note["first"] < 7200 and at - note["last"] <= 2700

def run_session(s, P, opts):
    notes = []; prev = None; turns = 0; log = []
    for t in s["thoughts"]:
        shown = [n for n in notes if can_join(n, t["at"])][:20]
        user, grammar = P.build(shown, t, prev if (prev in shown) else None, opts)
        raw = gen(wrap(P.SYSTEM, user), grammar=grammar, n=P.BUDGET).strip()
        reply = raw.split("\n")[0].strip()
        turns += 1
        target = P.parse2(raw, shown, notes) if hasattr(P, "parse2") else P.parse(reply, shown, notes)
        reply = raw.replace("\n", " | ")
        if isinstance(target, dict):
            note = target
        else:
            note = {"name": target, "thoughts": [], "first": t["at"], "texts": []}
            notes.append(note)
        note["thoughts"].append(t["n"]); note["last"] = t["at"]; note["texts"].append(t["text"])
        prev = note
        log.append((t["n"], t["note"], reply))
    return notes, turns, log

if __name__ == "__main__":
    name, mod = sys.argv[1], sys.argv[2]
    which = sys.argv[3] if len(sys.argv) > 3 else "quick"
    opts = dict(a.split("=", 1) for a in sys.argv[4:])
    P = importlib.import_module(mod)
    S = sessions()
    if which == "quick": ids = quick_ids()
    elif which == "tune":
        held = set(json.load(open(CORPUS + "/split.json"))["held"]); ids = [i for i in S if i not in held]
    else: ids = which.split(",")
    t0 = time.time(); turns = 0; made = 0; gold = 0
    for sid in ids:
        notes, n, log = run_session(S[sid], P, opts)
        turns += n; made += len(notes); gold += len({t["note"][0] for t in S[sid]["thoughts"]})
        write_result(name, sid, notes, n)
        if opts.get("show"):
            print(sid, " ".join(l[1] for l in log))
            for nn in notes: print("    %-40s %s" % (nn["name"][:40], nn["thoughts"]))
    print("%s: %d sessions, %d turns, %.0f s, notes made %d, marked subjects %d" % (name, len(ids), turns, time.time() - t0, made, gold))
    print(score(name))
