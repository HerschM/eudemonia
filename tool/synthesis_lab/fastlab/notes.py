"""notes.py <out name> <ids> [said] -- print the notes of sessions (with the thoughts when 'said')"""
import json, sys, os
from core import *
S = sessions()
for sid in sys.argv[2].split(","):
    r = json.load(open(os.path.join(OUT, sys.argv[1], sid + ".json"))); th = {t["n"]: t for t in S[sid]["thoughts"]}
    print("=" * 20, sid, S[sid]["speaker"])
    for n in r["notes"]:
        if len(sys.argv) > 3:
            for k in n["thoughts"]: print("   said %d: %s" % (k, th[k]["text"]))
        print("--- [%s] thoughts %s" % (n["folder"], n["thoughts"])); print(n["text"]); print()
