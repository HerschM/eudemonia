"""Runs the sessions of a cases file through one form with one request addition and stores the notes.
    python3 ptr_run.py --out DIR [--cases FILE] [--form todo|journal] [--variant base|A_verbatim|...|custom:<text>] [--ids a,b]
Results: DIR/<form>_<variant>.json, id -> {raw, note, slip_retry}. Sessions that are already in the file are skipped."""
import argparse
import json
import os
import sys
import ptr_lib as P

ap = argparse.ArgumentParser()
ap.add_argument("--out", required=True)
ap.add_argument("--cases", default=os.path.join(P.HERE, "ptr_cases.json"))
ap.add_argument("--form", default="todo")
ap.add_argument("--variant", default="base")
ap.add_argument("--ids", default="")
ap.add_argument("--tag", default="")
ap.add_argument("--trigger", default="all", help="all (the wide pointer list) or lf (only the latter / the former)")
a = ap.parse_args()
os.makedirs(a.out, exist_ok=True)
if a.trigger == "lf": P.TRIGGER = P.LF
if a.variant == "base": add = None
elif a.variant.startswith("custom:"): add = a.variant[7:]
else: add = P.VARIANTS[a.variant]
name = a.tag or a.variant if not a.variant.startswith("custom:") else a.tag
path = os.path.join(a.out, "%s_%s.json" % (a.form, name))
res = json.load(open(path)) if os.path.exists(path) else {}
cs = json.load(open(a.cases))
ids = set(a.ids.split(",")) if a.ids else None
for c in cs:
    if ids and c["id"] not in ids: continue
    if c["id"] in res: continue
    fn = P.write_todo if a.form == "todo" else P.write_journal
    res[c["id"]] = fn(c["texts"], add)
    json.dump(res, open(path, "w"), indent=1, ensure_ascii=False)
    print(c["id"], "done", file=sys.stderr)
print(path)
