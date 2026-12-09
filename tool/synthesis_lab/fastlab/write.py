"""write.py <out name> <write module> [quick|tune|ids] [key=value] -- writes one note per group of thoughts and scores it.
notes=gold (marked groups, default) | file:<out name> (groups of an earlier filing result); only=journal (Journal notes only)"""
import importlib, sys, time, json, os
from core import *

STATS = {"turns": 0, "rejected": 0, "retries": 0, "unwritten": 0, "out_words_wasted": 0}

def one_turn(W, texts, folder, opts):
    words = sum(len(t.split()) for t in texts)
    budget = int(words * 1.3) + 96
    u = W.user(texts) if not hasattr(W, "user2") else W.user2(texts, folder, opts or {})
    system = W.system_for(folder, texts, opts or {}) if hasattr(W, "system_for") else W.SYSTEM
    STATS["turns"] += 1
    return gen(wrap(system, u), n=budget).strip()

def write_piece(W, L, texts, folder, opts, part=False):
    """The app's `_writePiece`: first try, a retry with the long-thought text, then halves."""
    import checks
    note = one_turn(L if part else W, texts, folder, opts); p = checks.problem(note, texts)
    if p is None: return note
    STATS["rejected"] += 1; STATS["out_words_wasted"] += len(note.split())
    if p[1] and not part and L is not W and any(len(t.split()) >= checks.LONG_WORDS for t in texts):
        STATS["retries"] += 1
        note = one_turn(L, texts, folder, opts); p = checks.problem(note, texts)
        if p is None: return note
        STATS["rejected"] += 1; STATS["out_words_wasted"] += len(note.split())
    if len(texts) == 1: return None
    mid = (len(texts) + 1) // 2
    a = write_piece(W, L, texts[:mid], folder, opts); b = write_piece(W, L, texts[mid:], folder, opts) if a else None
    return checks.join(a, b) if a and b else None

def write_note(W, texts, folder=None, opts=None):
    """One note. A module with `second_try(note, texts)` (the request of a strict second try, or None when the reply is
    fine) gets one more turn with the same system text: a diary entry padded with things that were not said, or a
    correction the speaker made that is still in the note. The second reply is taken when it needs no further try."""
    note = write_note_once(W, texts, folder, opts)
    M = W.module_for(folder) if hasattr(W, "module_for") else W
    strict = M.second_try(note, texts) if note and hasattr(M, "second_try") else None
    if strict:
        STATS["strict"] = STATS.get("strict", 0) + 1
        again = gen(wrap(M.SYSTEM, strict), n=int(sum(len(t.split()) for t in texts) * 1.3) + 96).strip()
        import checks
        if again and checks.problem(again, texts) is None and M.second_try(again, texts) is None: return again
        STATS["strict_failed"] = STATS.get("strict_failed", 0) + 1
    return note

def write_note_once(W, texts, folder=None, opts=None):
    opts = opts or {}
    if not opts.get("checks"): return one_turn(W, texts, folder, opts)
    import checks, importlib
    L = importlib.import_module(opts["long"]) if opts.get("long") else W
    long_first = opts.get("route") == "long" and any(len(t.split()) >= checks.LONG_WORDS for t in texts)
    pieces = []; cur = []; words = 0
    for t in texts:
        w = len(t.split())
        if cur and words + w > checks.WRITE_LIMIT: pieces.append((cur, False)); cur = []; words = 0
        if w > checks.WRITE_LIMIT:
            pieces += [([p], True) for p in checks.split_sentences(t, checks.WRITE_LIMIT)]; continue
        cur.append(t); words += w
    if cur: pieces.append((cur, False))
    notes = []
    for ts, part in pieces:
        n = write_piece(L if long_first else W, L, ts, folder, opts, part)
        if n is None: STATS["unwritten"] += 1; return ""
        notes.append(n)
    out = notes[0]
    for n in notes[1:]: out = checks.join(out, n)
    return out

if __name__ == "__main__":
    name, mod = sys.argv[1], sys.argv[2]
    which = sys.argv[3] if len(sys.argv) > 3 else "quick"
    opts = dict(a.split("=", 1) for a in sys.argv[4:])
    W = importlib.import_module(mod); S = sessions()
    if which == "quick": ids = quick_ids()
    elif which == "tune":
        held = set(json.load(open(CORPUS + "/split.json"))["held"]); ids = [i for i in S if i not in held and not i.startswith("str-")]
    else: ids = which.split(",")
    src = opts.get("notes", "gold"); t0 = time.time(); n = 0
    for sid in ids:
        s = S[sid]; th = {t["n"]: t for t in s["thoughts"]}
        if src == "gold":
            d = {}
            for t in s["thoughts"]: d.setdefault(t["note"][0], []).append(t)
            groups = [(g, g[0]["folder"][0]) for g in d.values()]
        else:
            r = json.load(open(os.path.join(OUT, src[5:], sid + ".json")))
            groups = [([th[k] for k in x["thoughts"]], x["folder"]) for x in r["notes"]]
        notes = []; unwritten = []
        for g, folder in groups:
            if opts.get("only") == "journal" and (folder or "").split(" / ")[-1].strip().lower() != "journal": continue
            text = write_note(W, [m["text"] for m in g], folder, opts); n += 1
            raw = text  # the model's reply before code arranges it; kept so that changes in code can be tried without the model
            if text and hasattr(W, "arrange"):  # the form made by code (checklist form); a module may also look at the thoughts
                import inspect
                text = W.arrange(text, [m["text"] for m in g]) if len(inspect.signature(W.arrange).parameters) > 1 else W.arrange(text)
            if text: notes.append({"thoughts": [m["n"] for m in g], "folder": folder, "text": text, "raw": raw})
            else: unwritten += [m["n"] for m in g]
        d_ = os.path.join(OUT, name); os.makedirs(d_, exist_ok=True)
        json.dump({"id": sid, "mode": "once", "profile": "qwen3_4b", "model": "qwen3-4b.gguf", "runs": [],
                   "notes": [{"key": "S%d" % (i + 1), "folder": x["folder"], "style": "organised", "thoughts": x["thoughts"], "text": x["text"], "raw": x["raw"], "createdInRun": 1, "lastWrittenInRun": 1} for i, x in enumerate(notes)],
                   "unfiled": [], "unwritten": unwritten, "seconds": 0}, open(os.path.join(d_, sid + ".json"), "w"), ensure_ascii=False, indent=1)
    print("%s: %d sessions, %d notes, %.0f s" % (name, len(ids), n, time.time() - t0), STATS)
    import subprocess
    out = subprocess.run(["python3", "-B", REPO + "/tool/synthesis_lab/check.py", "--run", os.path.join(OUT, name)], capture_output=True, text=True, cwd=REPO).stdout
    print("\n".join(l for l in out.splitlines() if l.startswith("|") and not any(k in l for k in ("Folder", "together", "apart", "agreement", "Mixed", "Labels", "Top-level", "Phone", "Turns", "tokens", "Seconds"))))
