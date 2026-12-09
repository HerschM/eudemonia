#!/usr/bin/env python3
"""Measures how well the small decision model Laya files thoughts into folders and groups them
onto notes (a measurement, not a product change). Python 3.9, standard library only.

    llama-server -hf ggml-org/Laya-GGUF --host 127.0.0.1 --port 8177 -b 4096 -ub 4096
    python3 tool/synthesis_lab/laya_lab.py folders --out DIR
    python3 tool/synthesis_lab/laya_lab.py group --out DIR [--ids grp-,evd-001]

The server answers POST /v1/systemone. One request holds the text to judge (`state`) and named
questions; a `choice` question is `{"type": "choice", "instructions": "...", "criteria":
{option: description-or-null, ...}}` and is answered in one pass with
`{"answers": {name: {"choice": option, "probabilities": {option: p}, "confidence": c}}, "usage":
{"input_tokens": n}}`. The whole request must fit the server's physical batch (512 tokens by
default), which is why the server above is started with `-b 4096 -ub 4096`.

`folders`: one choice question per thought of corpus/folder_lab.json, for three folder lists.
`group`: the thoughts of every corpus session that is not held back, in time order, each filed in
a folder and then joined to an open note of that folder or started as a new note; the result files
are in the format of README Section 4, to be scored with check.py.
"""
import argparse
import glob
import json
import os
import statistics
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
CORPUS = os.path.join(HERE, "corpus")
sys.path.insert(0, HERE)

# ----------------------------------------------------------------------------------------------
# Settings and wordings (the questions put to the model live here, nowhere else)

SERVER_URL = "http://127.0.0.1:8177"
MODEL_FILE = "Laya-Q8_0.gguf"  # the file llama-server -hf ggml-org/Laya-GGUF loads
REQUEST_TIMEOUT_S = 120
RETRIES = 2

# What a thought is handed to the model as: "text" is the bare string, any other value is the key of
# an object holding it (`"message"` sends {"message": text}). "uncategorized" optionally replaces the
# description of the folder named Uncategorized.
# Options: "described" gives each option's description through the API's own `criteria` values;
# "inline" folds it into the option name (`Name: description`, no description field); "names"
# gives the names only.
UNCATEGORIZED_PLAIN = "unclear or incomplete text that fits none of the other folders"
FOLDER_WORDINGS = {
    # The first wordings tried: the thought as a bare string. "plain" and "inline" gave the same
    # answers (the server writes an option as `name: description` itself), and the corpus's
    # Uncategorized description ("only when the text fits none of these ...") drew most thoughts.
    "plain": {
        "instructions": "Which folder does this thought belong in?",
        "options": "described", "state": "text"},
    "inline": {
        "instructions": "Which folder does this thought belong in?",
        "options": "inline", "state": "text"},
    "names": {
        "instructions": "Which folder does this thought belong in?",
        "options": "names", "state": "text"},
    "dictated": {
        "instructions": "Someone dictated this note to themselves. Which folder should it be filed in?",
        "options": "described", "state": "text"},
    # The thought under the key `message`, with the folders' own descriptions unchanged.
    "message": {
        "instructions": "Which folder does this thought belong in?",
        "options": "described", "state": "message"},
    "message_names": {
        "instructions": "Which folder does this thought belong in?",
        "options": "names", "state": "message"},
    # The same with the description of Uncategorized replaced by a plain one. The best of the
    # wordings tried.
    "message_uncat": {
        "instructions": "Which folder does this thought belong in?",
        "options": "described", "state": "message", "uncategorized": UNCATEGORIZED_PLAIN},
}
DEFAULT_FOLDER_WORDING = "message_uncat"

# Options of the note question: "text" makes each note's text so far the option name itself;
# "numbered" names the options `Note 1`, `Note 2` ... and gives the text as their description.
# OTHER is the last option, the one that means "a different matter".
_SAME = "Is this thought about the same matter as one of these notes, or a different matter?"
_STRICT = ("Does this thought continue, correct or add to one of these notes (the same project, event, "
           "person, problem, decision or list), or is it a different matter?")
_OTHER_DESCRIPTION = "not about the same matter as any of the notes above"
NOTE_WORDINGS = {
    "text": {"instructions": _SAME, "options": "text", "state": "text",
             "other": "A different matter", "other_description": None},
    "numbered": {"instructions": _SAME, "options": "numbered", "state": "text",
                 "other": "A different matter", "other_description": _OTHER_DESCRIPTION},
    "text_msg": {"instructions": _SAME, "options": "text", "state": "message",
                 "other": "A different matter", "other_description": None},
    "numbered_msg": {"instructions": _SAME, "options": "numbered", "state": "message",
                     "other": "A different matter", "other_description": _OTHER_DESCRIPTION},
    "strict_msg": {"instructions": _STRICT, "options": "numbered", "state": "message",
                   "other": "A different matter", "other_description": _OTHER_DESCRIPTION},
    "strict_text_msg": {"instructions": _STRICT, "options": "text", "state": "message",
                        "other": "A different matter", "other_description": None},
    "text_other2": {"instructions": _SAME, "options": "text", "state": "text",
                    "other": "None of these, a different matter", "other_description": None},
    "text_which": {"instructions": ("Which of these notes is this thought about? Choose the last option "
                                    "when it is about a different matter."),
                   "options": "text", "state": "text",
                   "other": "A different matter", "other_description": None},
    "text_same": {"instructions": "Is this thought part of one of these notes?", "options": "text",
                  "state": "text", "other": "A different matter", "other_description": None},
}
DEFAULT_NOTE_WORDING = "numbered_msg"

NOTE_WORDS = 40  # a note's text so far is its thoughts joined and cut to this many words
NOTE_CUT_FROM = "start"  # "start" keeps the first words, "end" the last ones
OPEN_GAP_S = 45 * 60  # a thought may join a note whose latest thought is at most this far back ...
OPEN_SPAN_S = 2 * 3600  # ... and that began less than this long before the thought
MAX_THOUGHT_WORDS = 3000  # a longer thought is cut (never reached in the corpus)
MIN_THOUGHT_WORDS = 40  # the shortest a too-large request is cut down to
MAX_OPEN_NOTES_FALLBACK = 20  # when a note question is too large, only this many latest notes

# The four standard folders (the app's own descriptions, lib/features/synthesis/domain/folder_definition.dart).
DEFAULT_FOLDERS = [
    ("Work", "the job and the app or software being built; colleagues, clients, meetings, budgets, "
             "invoices, design, features, product plans, work travel."),
    ("Personal", "running the speaker's own life; shopping, errands, home, appointments, family "
                 "plans, places and things to remember."),
    ("Journal", "how the speaker feels; mood, sleep, health, exercise, reflections on the day."),
    ("Uncategorized", "only when the text fits none of these or makes no sense."),
]

# ----------------------------------------------------------------------------------------------
# The server


class ServerError(Exception):
    def __init__(self, message, too_large=False):
        Exception.__init__(self, message)
        self.too_large = too_large


def post(body, url=None):
    """One request to /v1/systemone: (answers, input tokens, milliseconds)."""
    data = json.dumps(body).encode("utf-8")
    last = None
    for attempt in range(RETRIES + 1):
        req = urllib.request.Request((url or SERVER_URL) + "/v1/systemone", data,
                                     {"Content-Type": "application/json"})
        started = time.time()
        try:
            with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_S) as f:
                out = json.load(f)
            ms = (time.time() - started) * 1000.0
            return out["answers"], (out.get("usage") or {}).get("input_tokens", 0), ms
        except urllib.error.HTTPError as e:
            try:
                msg = json.load(e).get("error", {}).get("message", "")
            except ValueError:
                msg = ""
            last = ServerError("HTTP %d: %s" % (e.code, msg), too_large="too large" in msg)
            if last.too_large:
                raise last
        except (urllib.error.URLError, OSError, ValueError, KeyError) as e:
            last = ServerError("%s: %s" % (type(e).__name__, e))
        time.sleep(0.5)
    raise last


def choose(state, instructions, criteria, state_as="text", url=None):
    """Asks one choice question. `criteria` is a list of (option name, description or None).
    Returns {choice, probabilities, confidence, tokens, ms, raw}."""
    names = [n for n, _ in criteria]
    if len(set(names)) != len(names):  # option names must be unique: tell equal ones apart
        seen, fixed = {}, []
        for n, d in criteria:
            seen[n] = seen.get(n, 0) + 1
            fixed.append((n if seen[n] == 1 else "%s (%d)" % (n, seen[n]), d))
        criteria = fixed
    body = {
        "state": state if state_as == "text" else {state_as: state},
        "questions": {"q": {"type": "choice", "instructions": instructions,
                            "criteria": dict((n, d) for n, d in criteria)}},
    }
    answers, tokens, ms = post(body, url)
    a = answers["q"]
    return {"choice": a["choice"], "probabilities": a.get("probabilities"),
            "confidence": a.get("confidence"), "tokens": tokens, "ms": ms, "names": [n for n, _ in criteria],
            "raw": json.dumps({"choice": a["choice"], "confidence": a.get("confidence"),
                               "probabilities": a.get("probabilities")}, ensure_ascii=False)}


# ----------------------------------------------------------------------------------------------
# Folder question


def folder_criteria(folders, mode, uncategorized=None):
    """(option name, description) pairs of a folder list under an options mode, and a map from the
    option name back to the folder name."""
    pairs, back = [], {}
    for name, description in folders:
        if uncategorized is not None and name == "Uncategorized":
            description = uncategorized
        if mode == "inline":
            key, desc = ("%s: %s" % (name, description) if description else name), None
        elif mode == "names":
            key, desc = name, None
        else:
            key, desc = name, (description or None)
        pairs.append((key, desc))
        back[key] = name
    return pairs, back


def cut_words(text, limit):
    w = text.split(" ")
    return text if len(w) <= limit else " ".join(w[:limit])


def ask_folder(text, folders, wording, url=None):
    """Files one thought. Returns the answer plus `folder` (the chosen folder name)."""
    pairs, back = folder_criteria(folders, wording["options"], wording.get("uncategorized"))
    limit = MAX_THOUGHT_WORDS
    while True:
        try:
            ans = choose(cut_words(text, limit), wording["instructions"], pairs, wording["state"], url)
            break
        except ServerError as e:
            if not e.too_large or limit <= MIN_THOUGHT_WORDS:
                raise
            limit = max(MIN_THOUGHT_WORDS, limit // 2)
    key = ans["choice"]
    ans["folder"] = back.get(key, key)
    ans["truncated"] = limit < len(text.split(" "))
    return ans


def speaker_folders(speaker):
    """[(name, description)] of a speaker's folder list."""
    folders = speaker.get("folders")
    if folders == "default":
        return list(DEFAULT_FOLDERS)
    return [(f["name"], f.get("description") or "") for f in folders]


def top_of(folder):
    return folder.split(" / ")[0]


# ----------------------------------------------------------------------------------------------
# Note question


def note_text(thought_texts):
    w = " ".join(thought_texts).split()
    if len(w) > NOTE_WORDS:
        w = w[:NOTE_WORDS] if NOTE_CUT_FROM == "start" else w[-NOTE_WORDS:]
    return " ".join(w)


def ask_note(text, open_notes, wording, url=None):
    """Asks whether a thought belongs to one of the open notes. Returns the answer plus `note`
    (the index into open_notes, or None for a different matter)."""
    shown = list(open_notes)
    limit = MAX_THOUGHT_WORDS
    while True:
        if wording["options"] == "numbered":
            pairs = [("Note %d" % (i + 1), note_text(n["texts"])) for i, n in enumerate(shown)]
        else:
            pairs = [(note_text(n["texts"]), None) for n in shown]
        pairs.append((wording["other"], wording["other_description"]))
        try:
            ans = choose(cut_words(text, limit), wording["instructions"], pairs, wording["state"], url)
            break
        except ServerError as e:
            if not e.too_large:
                raise
            if limit > MIN_THOUGHT_WORDS and limit > 200:
                limit = max(MIN_THOUGHT_WORDS, limit // 2)
            elif len(shown) > MAX_OPEN_NOTES_FALLBACK:
                shown = shown[-MAX_OPEN_NOTES_FALLBACK:]
            elif limit > MIN_THOUGHT_WORDS:
                limit = max(MIN_THOUGHT_WORDS, limit // 2)
            elif len(shown) > 1:
                shown = shown[-(len(shown) // 2):]
            else:
                raise
    names = ans["names"]
    idx = names.index(ans["choice"]) if ans["choice"] in names else len(names) - 1
    ans["note"] = None if idx >= len(shown) else open_notes.index(shown[idx])
    ans["truncated"] = limit < len(text.split(" ")) or len(shown) < len(open_notes)
    return ans


# ----------------------------------------------------------------------------------------------
# Command: folders


def summary_rows(results):
    """One row per speaker and list, and one per list over all speakers."""
    rows = []
    keys = []
    for r in results:
        k = (r["speaker"], r["list"])
        if k not in keys:
            keys.append(k)
    for lst in ("default", "top", "full"):
        group = [k for k in keys if k[1] == lst]
        group.append(("all", lst))
        for speaker, _ in group:
            part = [r for r in results if r["list"] == lst and (speaker == "all" or r["speaker"] == speaker)]
            if not part:
                continue
            hard = [r for r in part if r["hard"]]
            easy = [r for r in part if not r["hard"]]
            ms = [r["ms"] for r in part]
            share = lambda items, key: (sum(1 for r in items if r[key]) / len(items)) if items else None
            rows.append({
                "speaker": speaker, "list": lst,
                "folders": (part[0]["folders"] if len({r["folders"] for r in part}) == 1 else
                            "%d-%d" % (min(r["folders"] for r in part), max(r["folders"] for r in part))),
                "thoughts": len(part),
                "rightShare": share(part, "right"),
                "topRightShare": share(part, "topRight") if lst != "default" else None,
                "hardRightShare": share(hard, "right"), "hardThoughts": len(hard),
                "notHardRightShare": share(easy, "right"), "notHardThoughts": len(easy),
                "meanMs": statistics.mean(ms), "medianMs": statistics.median(ms),
            })
    return rows


def pct(x):
    return "   - " if x is None else "%4.1f%%" % (100.0 * x)


def print_folder_table(rows):
    head = "%-8s %-8s %5s %8s %7s %8s %7s %9s %8s %8s" % (
        "speaker", "list", "opts", "thoughts", "right", "topRight", "hard", "not hard", "mean ms", "med ms")
    print("right = chosen folder accepted; hard / not hard = share right among hard / not hard thoughts")
    print(head)
    print("-" * len(head))
    for r in rows:
        print("%-8s %-8s %5s %8d %7s %8s %7s %9s %8.0f %8.0f" % (
            r["speaker"], r["list"], r["folders"], r["thoughts"], pct(r["rightShare"]),
            pct(r["topRightShare"]), pct(r["hardRightShare"]), pct(r["notHardRightShare"]),
            r["meanMs"], r["medianMs"]))


def judge_folder(item, lst, chosen):
    """(right, topRight) of a chosen folder for one folder_lab item under a list."""
    if lst == "default":
        return chosen in item["default"], None
    tops = {top_of(f) for f in item["full"]}
    if lst == "top":
        ok = chosen in tops
        return ok, ok
    return chosen in item["full"], top_of(chosen) in tops


def lists_of(speaker):
    """The three folder lists of a speaker: the four standard ones, the top-level ones, all."""
    return {"default": list(DEFAULT_FOLDERS),
            "top": [f for f in speaker_folders(speaker) if " / " not in f[0]],
            "full": speaker_folders(speaker)}


def cmd_folders(args):
    wording = FOLDER_WORDINGS[args.folder_wording]
    with open(os.path.join(CORPUS, "speakers.json"), encoding="utf-8") as f:
        speakers = json.load(f)
    with open(os.path.join(CORPUS, "folder_lab.json"), encoding="utf-8") as f:
        items = json.load(f)
    if args.limit:
        items = items[:args.limit]
    os.makedirs(args.out, exist_ok=True)
    results = []
    started = time.time()
    order = []
    for i in items:
        if i["speaker"] not in order:
            order.append(i["speaker"])
    for speaker_id in order:
        lists = lists_of(speakers[speaker_id])
        for lst in ("default", "top", "full"):
            folders = lists[lst]
            for item in [i for i in items if i["speaker"] == speaker_id]:
                ans = ask_folder(item["text"], folders, wording, args.url)
                right, top_right = judge_folder(item, lst, ans["folder"])
                results.append({
                    "id": item["id"], "speaker": speaker_id, "list": lst, "folders": len(folders),
                    "hard": bool(item.get("hard")), "chosen": ans["folder"], "right": right,
                    "topRight": top_right, "ms": round(ans["ms"], 1), "inputTokens": ans["tokens"],
                    "confidence": ans["confidence"], "truncated": ans["truncated"]})
            print("done %s / %s (%.0f s)" % (speaker_id, lst, time.time() - started), file=sys.stderr)
    rows = summary_rows(results)
    with open(os.path.join(args.out, "folders.json"), "w", encoding="utf-8") as f:
        json.dump({"model": MODEL_FILE, "wording": args.folder_wording,
                   "instructions": wording["instructions"], "options": wording["options"],
                   "state": wording["state"], "seconds": round(time.time() - started, 1),
                   "summary": rows, "results": results}, f, indent=1, ensure_ascii=False)
    print_folder_table(rows)
    return 0


# ----------------------------------------------------------------------------------------------
# Command: group


def load_corpus_sessions():
    import lint
    sessions, _ = lint.load_sessions(CORPUS)
    return sorted(sessions, key=lambda s: s["id"])


def open_notes_for(notes, folder, t):
    """Notes of `folder` that a thought at second `t` can still join."""
    return [n for n in notes
            if n["folder"] == folder and t - n["last"] <= OPEN_GAP_S and t - n["first"] < OPEN_SPAN_S]


def group_session(session, speaker, folder_wording, note_wording, url=None):
    """Files and groups the thoughts of one session. Returns the result dict of README Section 4."""
    folders = speaker_folders(speaker)
    started = time.time()
    notes, turns, unfiled = [], [], []
    for th in sorted(session["thoughts"], key=lambda x: x["n"]):
        t = th["at"]
        try:
            fa = ask_folder(th["text"], folders, folder_wording, url)
        except ServerError as e:
            print("  %s thought %d: folder question failed: %s" % (session["id"], th["n"], e), file=sys.stderr)
            unfiled.append(th["n"])
            continue
        turns.append({"kind": "organise", "question": "folder", "thought": th["n"],
                      "promptTokens": fa["tokens"], "reusedPromptTokens": 0, "outputTokens": 0,
                      "ms": round(fa["ms"]), "hitOutputCap": False, "text": fa["raw"]})
        folder = fa["folder"]
        target = None
        candidates = open_notes_for(notes, folder, t)
        if candidates:
            try:
                na = ask_note(th["text"], candidates, note_wording, url)
                turns.append({"kind": "organise", "question": "note", "thought": th["n"],
                              "promptTokens": na["tokens"], "reusedPromptTokens": 0, "outputTokens": 0,
                              "ms": round(na["ms"]), "hitOutputCap": False, "text": na["raw"]})
                if na["note"] is not None:
                    target = candidates[na["note"]]
            except ServerError as e:  # failure isolation: the thought starts its own note
                print("  %s thought %d: note question failed: %s" % (session["id"], th["n"], e), file=sys.stderr)
        if target is None:
            target = {"key": "S%d" % (len(notes) + 1), "folder": folder, "thoughts": [], "texts": [],
                      "first": t, "last": t}
            notes.append(target)
        target["thoughts"].append(th["n"])
        target["texts"].append(th["text"])
        target["last"] = t
    return {
        "id": session["id"], "mode": "once", "profile": "laya", "model": MODEL_FILE,
        "runs": [{"index": 1, "at": session["thoughts"][-1]["at"],
                  "thoughts": [x["n"] for x in session["thoughts"]],
                  "turns": turns, "rejections": [], "unfiled": unfiled, "unwritten": []}],
        "notes": [{"key": n["key"], "folder": n["folder"], "style": "organised", "thoughts": n["thoughts"],
                   "text": "", "createdInRun": 1, "lastWrittenInRun": 1} for n in notes],
        "unfiled": unfiled, "unwritten": [],
        "seconds": round(time.time() - started, 2),
    }


def tune_sessions(sessions):
    with open(os.path.join(CORPUS, "split.json"), encoding="utf-8") as f:
        held = set(json.load(f)["held"])
    return [s for s in sessions if s["id"] not in held]


def cmd_group(args):
    folder_wording = FOLDER_WORDINGS[args.folder_wording]
    note_wording = NOTE_WORDINGS[args.note_wording]
    with open(os.path.join(CORPUS, "speakers.json"), encoding="utf-8") as f:
        speakers = json.load(f)
    sessions = tune_sessions(load_corpus_sessions())
    if args.ids:
        prefixes = [p for p in args.ids.split(",") if p]
        sessions = [s for s in sessions if any(s["id"].startswith(p) for p in prefixes)]
    os.makedirs(args.out, exist_ok=True)
    todo = [s for s in sessions if not os.path.isfile(os.path.join(args.out, s["id"] + ".json"))]
    total = sum(len(s["thoughts"]) for s in todo)
    print("%d sessions (%d thoughts) to run, %d already done" % (len(todo), total, len(sessions) - len(todo)),
          file=sys.stderr)
    done_thoughts, started = 0, time.time()
    for s in todo:
        result = group_session(s, speakers[s["speaker"]], folder_wording, note_wording, args.url)
        tmp = os.path.join(args.out, s["id"] + ".json.tmp")
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(result, f, indent=1, ensure_ascii=False)
        os.replace(tmp, os.path.join(args.out, s["id"] + ".json"))
        done_thoughts += len(s["thoughts"])
        elapsed = time.time() - started
        eta = elapsed / done_thoughts * (total - done_thoughts)
        print("%s done: %d thoughts, %d notes, %.1f s (%d/%d thoughts, ETA %.0f s)" % (
            s["id"], len(s["thoughts"]), len(result["notes"]), result["seconds"], done_thoughts, total, eta),
            file=sys.stderr)
    with open(os.path.join(args.out, "_laya_settings.json"), "w", encoding="utf-8") as f:
        json.dump({"model": MODEL_FILE, "folderWording": args.folder_wording, "folder": folder_wording,
                   "noteWording": args.note_wording, "note": note_wording, "noteWords": NOTE_WORDS,
                   "noteCutFrom": NOTE_CUT_FROM, "openGapSeconds": OPEN_GAP_S,
                   "openSpanSeconds": OPEN_SPAN_S}, f, indent=1)
    return 0


# ----------------------------------------------------------------------------------------------


def main(argv=None):
    ap = argparse.ArgumentParser(description="Measures Laya's folder choice and grouping on the synthesis corpus.")
    sub = ap.add_subparsers(dest="command", required=True)
    for name in ("folders", "group"):
        p = sub.add_parser(name)
        p.add_argument("--out", required=True, help="result folder (created when missing)")
        p.add_argument("--url", default=SERVER_URL, help="server address (default %(default)s)")
        p.add_argument("--folder-wording", default=DEFAULT_FOLDER_WORDING, choices=sorted(FOLDER_WORDINGS))
        if name == "group":
            p.add_argument("--note-wording", default=DEFAULT_NOTE_WORDING, choices=sorted(NOTE_WORDINGS))
            p.add_argument("--ids", help="comma-separated session ids or id prefixes")
        else:
            p.add_argument("--limit", type=int, help="only the first N thoughts (for trying)")
    args = ap.parse_args(argv)
    return cmd_folders(args) if args.command == "folders" else cmd_group(args)


if __name__ == "__main__":
    sys.exit(main())
