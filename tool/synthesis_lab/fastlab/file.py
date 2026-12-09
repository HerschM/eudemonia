"""file.py <out name> <question module> [quick|tune|ids] [key=value] -- whole filing: pairwise notes, then a folder per note.
folders=today|<module with DEFAULT and system(folders)>; descfile=<json> descform=k|s|names (descriptions as a user would type them); notes=pairwise|gold|each (gold: marked notes; each: every thought alone, the folder turn as today)"""
import importlib, sys, time, json
from core import *
import pw, folders as F

if __name__ == "__main__":
    name, mod = sys.argv[1], sys.argv[2]
    which = sys.argv[3] if len(sys.argv) > 3 else "quick"
    opts = dict(a.split("=", 1) for a in sys.argv[4:])
    P = importlib.import_module(mod); S = sessions(); SP = speakers()
    FM = importlib.import_module(opts["folders"]) if opts.get("folders", "today") != "today" else None
    if which == "quick": ids = quick_ids()
    elif which == "tune":
        held = set(json.load(open(CORPUS + "/split.json"))["held"]); ids = [i for i in S if i not in held]
    else: ids = which.split(",")
    if opts.get("only") == "default": ids = [i for i in ids if SP[S[i]["speaker"]]["folders"] == "default"]
    t0 = time.time(); turns = 0
    for sid in ids:
        s = S[sid]; mode = opts.get("notes", "pairwise")
        if mode == "pairwise":
            notes, n, _ = pw.run_session(s, P, opts); turns += n
            groups = [x["members"] for x in notes]
        elif mode == "gold":
            d = {}
            for t in s["thoughts"]: d.setdefault(t["note"][0], []).append(t)
            groups = list(d.values())
        else:
            groups = [[t] for t in s["thoughts"]]
        fl = F.folder_list(s["speaker"], SP, getattr(FM, "DEFAULT", None) if FM else None)
        who = SP[s["speaker"]]["who"].split(". ")[0].rstrip(".") + "." if opts.get("who") else None
        if FM and hasattr(FM, "system"): system = FM.system(fl, who=who)
        elif who: system = F.system_today(fl).replace("\nA short or unclear", "\nAbout the speaker: %s\n\nA short or unclear" % who)
        else: system = None
        items = [cut(" ".join(m["text"] for m in g), int(opts.get("fwords", 80))) for g in groups]
        if FM and opts.get("desc") in ("g2", "g3") and SP[s["speaker"]]["folders"] == "default":
            fl = FM.G2 if opts["desc"] == "g2" else FM.G3; system = FM.system(fl, who=who)
        if FM and opts.get("desc") in ("w3", "w4") and SP[s["speaker"]]["folders"] == "default":
            # The starter folders with neutral descriptions (G3) and the line the user gave about their work in the
            # introduction: as keywords (w3, from the "k" of workfile=<json>) or as a sentence (w4, its "s").
            line = json.load(open(opts["workfile"]))[s["speaker"]]["Work"]["k" if opts["desc"] == "w3" else "s"].rstrip(".")
            fl = [dict(f, description=f["description"] + " About the speaker's work: " + line + ".") if f["name"] == "Work" else f for f in FM.G3]
            system = FM.system(fl, who=None)
        elif FM and opts.get("desc") == "w7" and SP[s["speaker"]]["folders"] == "default":
            # The general wording of w5's Work description WITHOUT any line from the user: is it the line that helps, or the wording?
            work = "the speaker's job and everything done for it: its customers and clients, the jobs, orders and events done for them, suppliers, staff and colleagues, deadlines, money earned or owed for work."
            fl = [dict(f, description=work) if f["name"] == "Work" else f for f in FM.G3]
            system = FM.system(fl, who=None)
        elif FM and opts.get("desc") == "w5" and SP[s["speaker"]]["folders"] == "default":
            # As w1 (the line inside the Work description, before its general items), but with the line a user would type
            # (workfile=<json>, form=k|s) instead of the persona text; Personal and Journal as in G3.
            line = json.load(open(opts["workfile"]))[s["speaker"]]["Work"][opts.get("form", "k")].rstrip(".")
            work = {"1": "the speaker's job and everything done for it. About the job: %s. Its customers and clients, the jobs, orders and events done for them, suppliers, staff and colleagues, deadlines, money earned or owed for work.",
                    "2": "the speaker's job and everything done for it. About the job: %s. Its clients, orders, suppliers, staff and colleagues, deadlines, money earned or owed.",
                    "3": "the speaker's job (%s) and everything done for it: clients, orders, suppliers, staff and colleagues, deadlines, money earned or owed for work.",
                    "4": "the speaker's job and everything done for it. About the job: %s. Its customers and clients, the jobs and orders done for them, suppliers, staff and colleagues, deadlines, money earned or owed for work.",
                    "5": "the speaker's job and everything done for it. About the job: %s. Whatever is done for its customers and clients, its suppliers, staff and colleagues, deadlines, money earned or owed for work."}[opts.get("tpl", "1")] % line  # tpl=2|3: short enough for the app's 200 characters with a line of 50
            fl = [dict(f, description=work) if f["name"] == "Work" else f for f in FM.G3]
            system = FM.system(fl, who=None)
        elif FM and opts.get("desc", "").startswith("w") and SP[s["speaker"]]["folders"] == "default":
            fl = FM.personal(opts["desc"], SP[s["speaker"]]["who"]); system = FM.system(fl, who=None)
        if opts.get("descfile"):  # descriptions as a user would type them: descform=k (keywords) | s (sentences) | names (none)
            D = json.load(open(opts["descfile"])).get(s["speaker"], {}); form = opts.get("descform", "k")
            fl = [dict(f, description=("" if form == "names" else D[f["name"]][form]) if f["name"] in D else f["description"]) for f in fl]
            system = (FM or importlib.import_module("fd_note")).system(fl, who=who).replace(": \n", "\n")
        if opts.get("ex"):
            k = int(opts["ex"]); held_ = set(json.load(open(CORPUS + "/split.json"))["held"]); by = {}
            for oid in sorted(S, key=lambda i: __import__("hashlib").sha1(("ex:" + i).encode()).hexdigest()):
                o = S[oid]
                if o["speaker"] != s["speaker"] or oid == sid or oid in held_ or oid.startswith("str-"): continue
                seen = set()
                for t in o["thoughts"]:
                    if t["note"][0] in seen: continue
                    seen.add(t["note"][0]); by.setdefault(t["folder"][0], [])
                    if len(by[t["folder"][0]]) < k: by[t["folder"][0]].append(cut(t["text"], int(opts.get("exwords", 10))))
            lines = "".join('- %s: %s\n' % (f["name"], "; ".join('"%s"' % x for x in by[f["name"]])) for f in fl if by.get(f["name"]))
            base = system or F.system_today(fl)
            marker = "\nAbout the speaker" if "\nAbout the speaker" in base else ("\nA short or unclear" if "\nA short or unclear" in base else "\nExample:")
            system = base.replace(marker, "\nNotes the speaker already has in these folders:\n" + lines + marker, 1) if lines else base
        chosen = F.choose(items, fl, system=system, batch=int(opts.get("batch", 5)), word=opts.get("word", "Thoughts"))
        write_result(name, sid, [{"thoughts": [m["n"] for m in g], "folder": f, "name": cut(g[0]["text"], 5)} for g, f in zip(groups, chosen)], turns)
    print("%s: %d sessions, %.0f s" % (name, len(ids), time.time() - t0))
    print(score(name))
