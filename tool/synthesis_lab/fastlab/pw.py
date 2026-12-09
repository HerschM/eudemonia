"""pw.py <out name> <question module> [quick|tune|ids] [key=value] -- pairwise filing: each thought is compared with the
open notes, most recently touched first; it joins the first note the model calls the same matter, else starts a note.
order=recent|all (all: ask every note, join the most recent "same")"""
import importlib, sys, time, json
from core import *
import re
STOP = set("that this with from have will they them their there then than what when where which would could should about because just also been were your into some more very still going need want think thing things really back over only after before again today tomorrow tonight week".split())
NUM = False  # num=1: tokens with a digit count as distinctive words from two characters on ("900", "19th")
def content(text):
    return {w[:6] for w in re.findall(r"[a-z0-9]+", text.lower())
            if (len(w) >= 4 and w not in STOP) or (NUM and len(w) >= 2 and any(c.isdigit() for c in w))}
def numbers(text):
    return {w for w in re.findall(r"[a-z0-9]+", text.lower()) if len(w) >= 2 and any(c.isdigit() for c in w)}

def run_session(s, P, opts):
    global NUM
    NUM = bool(opts.get("num"))
    notes = []; turns = 0; log = []
    for t in s["thoughts"]:
        cand = [n for n in notes if t["at"] - n["first"] < 7200 and t["at"] - n["last"] <= 2700]
        cand.sort(key=lambda n: -n["last"])
        if opts.get("lex"):
            k = int(opts.get("max", 4)); recent, rest = cand[:k], cand[k:]
            tw = content(t["text"])
            scored = sorted(((len(tw & content(" ".join(m["text"] for m in n["members"]))), n["last"], i) for i, n in enumerate(rest)), reverse=True)
            cand = recent + [rest[i] for sc, _, i in scored[:int(opts["lex"])] if sc >= 1]
        else:
            cand = cand[:int(opts.get("max", 8))]
        hit = None; answers = []; sames = []
        opener = re.match(r"^(and|also|oh|plus|sorry|actually|no|correction|same|ok|okay|right|so)\b", t["text"].strip().lower()) is not None
        ask_all = opts.get("order") == "all" or (opts.get("order") == "opener" and opener)
        for n in cand:
            a = P.ask(n["members"], t, opts, latest=(n is cand[0])) if getattr(P, "LATEST", False) else P.ask(n["members"], t, opts)
            turns += 1; answers.append((n["members"][0]["n"], a))
            if a == "same":
                sames.append(n)
                if not ask_all: break
        if sames:
            if len(sames) == 1: hit = sames[0]
            else:
                tw = content(t["text"])
                hit = max(sames, key=lambda n: (len(tw & content(" ".join(m["text"] for m in n["members"]))), n["last"]))
        if hit is None and opts.get("rescue") and cand:
            tw = content(t["text"]); best = max(cand, key=lambda n: (len(tw & content(" ".join(m["text"] for m in n["members"]))), n["last"]))
            if len(tw & content(" ".join(m["text"] for m in best["members"]))) >= int(opts["rescue"]): hit = best
        if hit is None:
            hit = {"members": [], "first": t["at"], "thoughts": []}; notes.append(hit)
        hit["members"].append(t); hit["thoughts"].append(t["n"]); hit["last"] = t["at"]
        log.append((t["n"], t["note"], answers))
    return notes, turns, log

if __name__ == "__main__":
    name, mod = sys.argv[1], sys.argv[2]
    which = sys.argv[3] if len(sys.argv) > 3 else "quick"
    opts = dict(a.split("=", 1) for a in sys.argv[4:])
    P = importlib.import_module(mod); S = sessions()
    if which == "quick": ids = quick_ids()
    elif which == "tune":
        held = set(json.load(open(CORPUS + "/split.json"))["held"]); ids = [i for i in S if i not in held]
    else: ids = which.split(",")
    t0 = time.time(); turns = 0; made = 0; gold = 0; nth = 0
    for sid in ids:
        notes, n, log = run_session(S[sid], P, opts)
        turns += n; made += len(notes); gold += len({t["note"][0] for t in S[sid]["thoughts"]}); nth += len(S[sid]["thoughts"])
        write_result(name, sid, [{"thoughts": x["thoughts"], "name": cut(x["members"][0]["text"], 5)} for x in notes], n)
    print("%s: %d sessions, %d thoughts, %d turns (%.2f per thought), %.0f s, notes made %d, marked subjects %d" % (name, len(ids), nth, turns, turns / nth, time.time() - t0, made, gold))
    print(score(name))
