"""cost.py -- phone-time estimate of the pairwise filing on the quick subset (reading 9.75 tok/s, writing 2.9 tok/s, off screen)"""
import json, urllib.request, sys
from core import *
import q_same1, pw
READ, WRITE = 9.75, 2.9
def ntok(text):
    req = urllib.request.Request("http://127.0.0.1:%d/tokenize" % PORT, json.dumps({"content": text, "add_special": True, "parse_special": True}).encode(), {"Content-Type": "application/json"})
    return len(json.load(urllib.request.urlopen(req))["tokens"])
fixed = ntok(wrap(q_same1.SYSTEM, "")) 
print("fixed instruction text: %d tokens = %.0f s off screen, %.0f s on screen" % (fixed, fixed / READ, fixed / 16.5))
S = sessions(); opts = dict(a.split("=", 1) for a in sys.argv[1:])
tot_q = tot_tok = th = runs = 0
orig = q_same1.gen
def counting(prompt, **kw):
    global tot_q, tot_tok
    tot_q += 1; tot_tok += ntok(prompt) - fixed
    return orig(prompt, **kw)
q_same1.gen = counting
for sid in quick_ids():
    notes, n, log = pw.run_session(S[sid], q_same1, opts); th += len(S[sid]["thoughts"]); runs += 1
print("%d thoughts, %d questions (%.2f per thought), %.0f tokens read per question" % (th, tot_q, tot_q / th, tot_tok / tot_q))
per_thought = (tot_tok / READ + tot_q * (1 / WRITE)) / th
print("per thought: %.1f s; per run of %.1f thoughts: fixed %.0f s + %.0f s" % (per_thought, th / runs, fixed / READ, per_thought * th / runs))
