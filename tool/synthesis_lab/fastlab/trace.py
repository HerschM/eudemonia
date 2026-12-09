"""trace.py <prompt module> <ids> [key=value] -- thoughts and raw answers"""
import importlib, sys
from core import *
import subj
P = importlib.import_module(sys.argv[1]); S = sessions(); opts = dict(a.split("=", 1) for a in sys.argv[3:])
for sid in sys.argv[2].split(","):
    notes, n, log = subj.run_session(S[sid], P, opts)
    print("==", sid)
    for t, l in zip(S[sid]["thoughts"], log):
        print(" %d [%s] %s\n       -> %s" % (t["n"], t["note"], t["text"][:170], l[2]))
