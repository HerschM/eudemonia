"""Templated sessions of the hard shape ("... whether X or not and whether Y or not. With the latter ..."): 14 subjects in 4
framings (56 sessions) to get a count that one hand-written set cannot give, and a mechanical pass test.
    python3 ptr_fuzz.py make             writes ptr_cases_fuzz.json
    python3 ptr_fuzz.py grade RES.json   prints, for a result file of ptr_run.py, how many notes pass mechanically and the ids that do not
Mechanical pass (certainly KEPT): the note holds "the latter", both questions' key words stand before it, and the note holds at least
as many "or not" as the thoughts. Everything else must be read by a person (a resolved pointer is correct too, but is not counted here)."""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# (question 1, question 2, consequence, key 1, key 2, branch of the consequence)
SUBJECTS = [
    ("I tell my landlord about the leak", "I fix it myself first", "the damp spreads through the whole wall and he blames me", "landlord", "myself", "neg"),
    ("we book the cottage now", "we ask the Hendersons along", "it gets expensive and awkward", "cottage", "Hendersons", "pos"),
    ("I tell Maria I saw her ex", "I mention it to Pablo", "he hears it from someone else and the whole thing blows up", "Maria", "Pablo", "neg"),
    ("you send the invoice today", "you chase it by phone", "they just forget about it", "invoice", "phone", "neg"),
    ("I go to the team dinner", "I stay for drinks after", "I am wrecked the next day", "dinner", "drinks", "pos"),
    ("we move the wedding to June", "we cut the guest list", "Mum won't speak to us for a year", "wedding", "guest list", "pos"),
    ("I take the job in Leeds", "I ask for a remote day", "I'm commuting four hours a day", "Leeds", "remote", "neg"),
    ("you reply to his message", "you call him first", "he keeps the silence going", "reply", "call him", "neg"),
    ("I sign the lease now", "I get the repairs in writing", "I have no proof later when they deny it", "lease", "writing", "neg"),
    ("we get a dog", "we fence the garden", "it runs off in the first week", "dog", "fence", "neg"),
    ("I confront Ravi at the meeting", "I email him beforehand", "he gets defensive before we even meet", "Ravi", "email", "pos"),
    ("she takes the pills", "she sees the doctor again", "nobody adjusts the dose", "pills", "doctor", "neg"),
    ("I rent the van", "I hire help for the lifting", "my back is gone by Sunday", "van", "lifting", "neg"),
    ("I accept the offer", "I negotiate the salary first", "I regret it for years", "offer", "salary", "neg"),
]

def build():
    out = []
    for n, (q1, q2, cons, k1, k2, br) in enumerate(SUBJECTS, 1):
        truth = "latter = the second question (%s or not); the consequence (%s) belongs to the %s branch of it" % (q2, cons, "NOT-doing" if br == "neg" else "doing")
        frames = [
            ["Right, so there are two things to decide, whether %s or not and whether %s or not. With the latter %s." % (q1, q2, cons)],
            ["Spent most of tonight going over this again.",
             "It comes down to whether %s or not and whether %s or not. With the latter %s." % (q1, q2, cons),
             "Need to sleep on it and decide by Friday."],
            ["Honestly the way I see it is whether %s or not, and whether %s or not, and with the latter %s." % (q1, q2, cons)],
            ["There are two questions here, whether %s or not and whether %s or not." % (q1, q2),
             "With the latter %s, I'm fairly sure." % cons],
        ]
        for f, texts in enumerate(frames, 1):
            out.append({"id": "fz-%02d%s" % (n, "abcd"[f - 1]), "kind": "templated hard shape (%s branch)" % br, "pointer": "the latter",
                        "texts": texts, "truth": truth, "keys": [k1, k2], "branch": br})
    return out

def passes(case, note):
    low = note.lower()
    m = re.search(r"\blatter\b", low)
    if not m: return False
    for k in case["keys"]:
        i = low.find(k.lower())
        if i < 0 or i > m.start(): return False
    ornot = lambda s: len(re.findall(r"\bor not\b", s, re.I))
    return ornot(note) >= ornot(" ".join(case["texts"]))

if __name__ == "__main__":
    if sys.argv[1] == "make":
        c = build(); json.dump(c, open(os.path.join(HERE, "ptr_cases_fuzz.json"), "w"), indent=1, ensure_ascii=False); print(len(c))
    else:
        cases = {c["id"]: c for c in json.load(open(os.path.join(HERE, "ptr_cases_fuzz.json")))}
        res = json.load(open(sys.argv[2]))
        ok = [i for i in res if i in cases and passes(cases[i], res[i]["note"])]
        bad = [i for i in res if i in cases and i not in ok]
        print("mechanical pass %d of %d; to read: %s" % (len(ok), len(ok) + len(bad), " ".join(sorted(bad))))
