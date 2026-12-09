"""mv.py <out name> [quick|tune|ids] [key=value] -- one turn per thought: all open notes are listed and the model gives a verdict per note"""
import sys, time, json
from core import *
N1 = "1. The gig is on the 14th, the set list is nearly done and the van is booked.\n"
N2 = "2. The tomatoes need staking before the weekend.\n"
N3 = "3. I keep wondering whether I am any good at my job.\n"
SYSTEM = ("You sort one person's spoken thoughts into notes. A note is about one matter: one task, event, problem, plan, decision or feeling. You are shown the notes so far, numbered, and one new thought. For every note, decide whether the new thought belongs in it.\n"
 'Write "same" for a note when the new thought continues the matter of that note, adds a detail to it or corrects something in it.\n'
 'Write "other" for a note when the new thought is about another matter, also when both involve the same person, client, project or place, or are the same kind of thing (two different errands, two different worries).\n'
 'A thought belongs in one note at most. When it is about a matter that no note has, every note gets "other".\n\n'
 'Example:\nNotes:\n' + N1 + N2 + 'New thought: Also ask Rhys if he can drive the van.\nAnswer:\n1: same\n2: other\n\n'
 'Example:\nNotes:\n' + N1 + N2 + 'New thought: I keep wondering whether I am any good at my job.\nAnswer:\n1: other\n2: other\n\n'
 'Example:\nNotes:\n' + N1 + N2 + N3 + 'New thought: And the beans.\nAnswer:\n1: other\n2: same\n3: other\n\n'
 'Example:\nNotes:\n' + N1 + N2 + N3 + 'New thought: Mum sounded tired on the phone, I should visit more often.\nAnswer:\n1: other\n2: other\n3: other\n\n'
 'Example:\nNotes:\n1. Dentist on Thursday at 8.30, bring the insurance card.\nNew thought: The invoice for the Harlow kitchen is still unpaid.\nAnswer:\n1: other')

def run_session(s, opts):
    notes = []; turns = 0; words = int(opts.get("words", 40))
    for t in s["thoughts"]:
        cand = [n for n in notes if t["at"] - n["first"] < 7200 and t["at"] - n["last"] <= 2700]
        cand = sorted(cand, key=lambda n: -n["last"])[:int(opts.get("max", 8))]
        cand.sort(key=lambda n: n["first"])
        hit = None
        if cand:
            if opts.get("body", "all") == "all": lines = ["%d. %s" % (i + 1, cut(" ".join(m["text"] for m in n["members"]), words)) for i, n in enumerate(cand)]
            else: lines = ["%d. %s" % (i + 1, cut(n["members"][0]["text"], words)) for i, n in enumerate(cand)]
            user = "Notes:\n%s\nNew thought: %s\nAnswer:" % ("\n".join(lines), cut(t["text"], 150))
            g = 'root ::= ' + ' "\\n" '.join('"%d: " v' % (i + 1) for i in range(len(cand))) + '\nv ::= "same" | "other"\n'
            raw = gen(wrap(SYSTEM, user), grammar=g, n=6 * len(cand) + 2); turns += 1
            same = [cand[i] for i, l in enumerate(raw.strip().split("\n")) if i < len(cand) and l.strip().endswith("same")]
            if same: hit = max(same, key=lambda n: n["last"])
        if hit is None:
            hit = {"members": [], "first": t["at"], "thoughts": []}; notes.append(hit)
        hit["members"].append(t); hit["thoughts"].append(t["n"]); hit["last"] = t["at"]
    return notes, turns

if __name__ == "__main__":
    name = sys.argv[1]; which = sys.argv[2] if len(sys.argv) > 2 else "quick"
    opts = dict(a.split("=", 1) for a in sys.argv[3:]); S = sessions()
    if which == "quick": ids = quick_ids()
    elif which == "tune":
        held = set(json.load(open(CORPUS + "/split.json"))["held"]); ids = [i for i in S if i not in held]
    else: ids = which.split(",")
    t0 = time.time(); turns = made = gold = nth = 0
    for sid in ids:
        notes, n = run_session(S[sid], opts)
        turns += n; made += len(notes); gold += len({t["note"][0] for t in S[sid]["thoughts"]}); nth += len(S[sid]["thoughts"])
        write_result(name, sid, [{"thoughts": x["thoughts"], "name": cut(x["members"][0]["text"], 5)} for x in notes], n)
    print("%s: %d sessions, %d thoughts, %d turns, %.0f s, notes made %d, marked subjects %d" % (name, len(ids), nth, turns, time.time() - t0, made, gold))
    print(score(name))
