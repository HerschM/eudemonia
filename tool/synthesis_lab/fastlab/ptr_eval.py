"""Evaluates the code checks of ptr_lib on stored baseline notes against the hand labels.
    python3 ptr_eval.py ptr_judgments.json RESULT.json[,RESULT2.json,...] [lf]
ptr_judgments.json: the labels (K kept, L lost, R reversed; every id not listed under failures.base is K); RESULT: outputs of
ptr_run.py for the baseline (--variant base), comma-separated, for the sessions of ptr_cases*.json (the user's own case is not
stored in the repository and is not evaluated here). "lf" restricts the evaluation to sessions with "the latter" / "the former".
For every check it prints how many L/R notes it flags, how many K notes it flags wrongly and how many sessions would be retried."""
import json
import re
import sys
import os
import ptr_lib as P

J = json.load(open(sys.argv[1])); res = {}
for f in sys.argv[2].split(","): res.update(json.load(open(f)))
cases = {}
for f in ("ptr_cases.json", "ptr_cases_hard.json", "ptr_cases_heldout.json", "ptr_cases_fuzz.json"):
    for c in json.load(open(os.path.join(P.HERE, f))): cases[c["id"]] = c
labels = {i: J["failures"]["base"].get(i, "K") for i in res if i in cases}
if len(sys.argv) > 3 and sys.argv[3] == "lf":
    labels = {i: l for i, l in labels.items() if any(P.LF.search(t) for t in cases[i]["texts"])}

def neg_drop(t, n):
    a = len(re.findall(r"\b(?:not|never|n't|no)\b", " ".join(t), re.I)); b = len(re.findall(r"\b(?:not|never|n't|no)\b", n, re.I))
    return b < a

CHECKS = {
    "C1 thoughts have a pointer phrase, note has none": P.check_missing_pointer,
    "C1b a pointer phrase of the thoughts is missing in the note": P.check_missing_phrase,
    "C3 fewer 'or not' in the note than in the thoughts": P.check_orcount,
    "C4 fewer negation words (not, never, n't, no)": neg_drop,
    "C1b or C3": lambda t, n: P.check_missing_phrase(t, n) or P.check_orcount(t, n),
    "C1b or C3 or C4": lambda t, n: P.check_missing_phrase(t, n) or P.check_orcount(t, n) or neg_drop(t, n),
}
for pct in (50, 70, 90):
    CHECKS["C2 overlap of pointer sentence + previous sentence with the note < %d%%" % pct] = (lambda pct: lambda t, n: P.check_overlap(t, n, pct))(pct)
ids = [i for i in labels if i in res and i in cases]
bad = [i for i in ids if labels[i] != "K"]; good = [i for i in ids if labels[i] == "K"]
print("sessions %d: lost/reversed %d, kept %d" % (len(ids), len(bad), len(good)))
for name, fn in CHECKS.items():
    caught = [i for i in bad if fn(cases[i]["texts"], res[i]["note"])]
    wrong = [i for i in good if fn(cases[i]["texts"], res[i]["note"])]
    print("%-62s caught %d/%d  wrongly flagged %d/%d  retries %d  missed %s" % (name, len(caught), len(bad), len(wrong), len(good), len(caught) + len(wrong), sorted(set(bad) - set(caught))))
