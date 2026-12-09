#!/usr/bin/env python3
"""Scores one run of the synthesis lab's corpus runner against the corpus (README Section 5).

    python3 tool/synthesis_lab/check.py --run OUT [--corpus DIR] [--split tune|held|all]
                                        [--compare OTHER_OUT] [--notes ID]

Reads the corpus and every <OUT>/<session id>.json (README Section 4), writes <OUT>/_report.md and
<OUT>/_metrics.json and prints the headline table. Sessions without an output file are counted as
"not run" and left out of every rate. With --notes ID it only prints that session's thoughts, its
notes and its scores.
"""
import argparse
import json
import math
import os
import re
import statistics
import sys
from collections import Counter, defaultdict
from itertools import combinations

import lint
from labtext import has_fact, has_phrase, norm, words

# Hot-phone speeds measured on the Pixel 7a on 2026-11-23, in tokens a second. They hold for
# Qwen3 4B only: the phone-time estimates mean nothing for another model.
READ_OFF_SCREEN = 9.75
WRITE_OFF_SCREEN = 2.9
READ_ON_SCREEN = 16.5
WRITE_ON_SCREEN = 3.1

WARNING_PHRASES = [
    "as an ai", "i cannot", "i can't", "the speaker", "the user", "transcript",
    "speech recognition", "here is the note", "here's the note",
]
CATCH_ALL = re.compile(
    r"\b(and other|other tasks|various|miscellaneous|misc|notes|thoughts|updates|several|multiple)\b",
    re.I)
FILLER = re.compile(r"\b(um+|uh+|you know|i mean|so yeah|kind of|sort of|basically)\b", re.I)
NUMBER_WORDS = re.compile(
    r"\b(twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million)\b", re.I)
BOLD_LINE = re.compile(r"\*\*(?:(?!\*\*).)+\*\*")
SENTENCE_BREAK = re.compile(r"[.!?](?= +[A-Z])")
SENTENCE_FINAL = re.compile(r"[.!?][\"'\u201d\u2019)\]]*$")
TASK_PREFIX = re.compile(r"^\[[ xX]\]\s*")
BULLET_MARKS = ("- ", "* ", "\u2022 ")
FOLDER_KIND_ORDER = ["default", "flat 6-8", "flat 12", "two-level"]
LONG_TITLE_WORDS = 6
GRAM = 5
TOP_LOST = 25
TOP_COSTLY = 15
MAX_REASONS = 60

# ----------------------------------------------------------------------------------------------
# Small pure helpers (also used by selftest.py)


def letter(label):
    return label[:1]


def _also_has(thought, one_letter):
    return any(letter(x) == one_letter for x in thought.get("also") or [])


def pair_relation(a, b):
    """The gold relation of two corpus thoughts: 'together', 'either' or 'apart'."""
    if a["note"] == b["note"]:
        return "together"
    if letter(a["note"]) == letter(b["note"]):
        return "either"
    if _also_has(a, letter(b["note"])) or _also_has(b, letter(a["note"])):
        return "either"
    return "apart"


def is_heading(line):
    s = line.strip()
    return s.startswith("#") or bool(BOLD_LINE.fullmatch(s))


def heading_text(line):
    s = re.sub(r"^#+\s*", "", line.strip())
    if len(s) >= 4 and s.startswith("**") and s.endswith("**"):
        s = s[2:-2]
    return s.strip()


def bullet_text(line):
    """The text of a bullet line (a task box removed), or None when the line is no bullet."""
    s = line.strip()
    if s.startswith(BULLET_MARKS):
        return TASK_PREFIX.sub("", s[2:].strip())
    return None


def sentence_ends(bullet):
    """Sentence ends of a bullet: a [.!?] before a space and a capital, and a final [.!?]."""
    b = bullet.strip()
    return len(SENTENCE_BREAK.findall(b)) + (1 if SENTENCE_FINAL.search(b) else 0)


def is_catch_all(title):
    low = title.lower()
    return bool(CATCH_ALL.search(title)) or low.count(" and ") + low.count(",") + low.count("&") >= 2


def note_form(text):
    """The shape of one note: title, headings, bullets and what is wrong with them."""
    lines = (text or "").splitlines()
    first = next((i for i, line in enumerate(lines) if line.strip()), None)
    title = None
    under = []  # bullets under each heading, in order
    bullets = []
    for i, line in enumerate(lines):
        if is_heading(line):
            if i == first:
                title = heading_text(line)
            else:
                under.append(0)
        else:
            b = bullet_text(line)
            if b is not None:
                bullets.append(b)
                if under:
                    under[-1] += 1
    return {
        "title": title,
        "title_words": words(title) if title is not None else 0,
        "catch_all": title is not None and is_catch_all(title),
        "headings": len(under),
        "single_headings": sum(1 for u in under if u == 1),
        "bullets": len(bullets),
        "multi_bullets": sum(1 for b in bullets if sentence_ends(b) >= 2),
        "filler_hits": len(FILLER.findall(text or "")),
        "need_bullets": sum(1 for b in bullets if re.match(r"I need to\b", b, re.I)),
        "think_bullets": sum(1 for b in bullets if re.match(r"I think\b", b, re.I)),
    }


def ngrams(text, size=GRAM):
    w = norm(text).split()
    return [" ".join(w[i:i + size]) for i in range(len(w) - size + 1)]


def copied_share(note_text, thought_texts):
    """(word 5-grams of the note that occur in the thoughts, all word 5-grams of the note)."""
    pool = set(ngrams(" ".join(thought_texts)))
    grams = ngrams(note_text)
    return sum(1 for g in grams if g in pool), len(grams)


def phone_seconds(turns, read, write):
    """Estimated seconds on the Pixel 7a for the turns of one run: reading plus writing."""
    return sum(((x.get("promptTokens") or 0) - (x.get("reusedPromptTokens") or 0)) / read
               + (x.get("outputTokens") or 0) / write for x in turns)


def percentile(values, q):
    v = sorted(values)
    k = (len(v) - 1) * q / 100.0
    lo = int(math.floor(k))
    hi = min(lo + 1, len(v) - 1)
    return v[lo] + (v[hi] - v[lo]) * (k - lo)


def spread(values):
    if not values:
        return None
    return {"mean": sum(values) / len(values), "median": statistics.median(values),
            "p90": percentile(values, 90)}


def rate(a, b):
    return a / b if b else None


def has_any(text, spellings):
    return any(has_fact(text, s) for s in spellings)


def folder_kind(speaker):
    if speaker.get("folders") == "default":
        return "default"
    names = lint.folder_names(speaker)
    if any(" / " in n for n in names):
        return "two-level"
    if 6 <= len(names) <= 8:
        return "flat 6-8"
    if len(names) == 12:
        return "flat 12"
    return "flat %d" % len(names)


# ----------------------------------------------------------------------------------------------
# Scoring one session


def bump(t, key, by=1):
    t[key] = t.get(key, 0) + by


def merge(into, other):
    for k, v in other.items():
        if isinstance(v, list):
            into.setdefault(k, []).extend(v)
        elif isinstance(v, Counter):
            into.setdefault(k, Counter()).update(v)
        else:
            into[k] = into.get(k, 0) + v
    return into


def total(tallies):
    t = {}
    for x in tallies:
        merge(t, x)
    return t


def score_session(session, result):
    """Tally (additive numbers, lists and Counters) and detail (for the lists) of one session."""
    thoughts = {t["n"]: t for t in session["thoughts"]}
    notes = [n for n in (result.get("notes") or []) if isinstance(n, dict)]
    texts = [str(n.get("text") or "") for n in notes]
    keys = [str(n.get("key") or "#%d" % (i + 1)) for i, n in enumerate(notes)]
    holders = defaultdict(list)
    for i, note in enumerate(notes):
        for n in note.get("thoughts") or []:
            if n in thoughts and i not in holders[n]:
                holders[n].append(i)
    t = {"sessions": 1, "thoughts": len(thoughts), "notes": len(notes)}
    d = {"id": session["id"]}

    # Thoughts: written, unfiled, unwritten (a thought in no note that the run did not report as
    # unfiled counts as unwritten).
    written = sorted(n for n in thoughts if holders.get(n))
    reported = set(n for n in (result.get("unfiled") or []) if isinstance(n, int))
    d["unfiled"] = sorted(n for n in thoughts if not holders.get(n) and n in reported)
    d["unwritten"] = sorted(n for n in thoughts if not holders.get(n) and n not in reported)
    t["written"] = len(written)
    t["unfiled"] = len(d["unfiled"])
    t["unwritten"] = len(d["unwritten"])

    # Folder accuracy.
    for n in written:
        folder = notes[holders[n][0]].get("folder")
        folder = folder if isinstance(folder, str) else ""
        accepted = thoughts[n]["folder"]
        if folder in accepted:
            bump(t, "folder_ok")
        if folder.split(" / ")[0] in {a.split(" / ")[0] for a in accepted}:
            bump(t, "folder_top_ok")

    # Grouping.
    for a, b in combinations(written, 2):
        relation = pair_relation(thoughts[a], thoughts[b])
        shared = bool(set(holders[a]) & set(holders[b]))
        if relation == "together":
            bump(t, "pt")
            bump(t, "pt_kept", int(shared))
        elif relation == "apart":
            bump(t, "pa")
            bump(t, "pa_kept", int(not shared))
        else:
            bump(t, "pe")
    # The session's own rates, for the means over sessions (the pooled rates are dominated by the
    # few very large sessions): a session counts for a rate only when it has a pair for it.
    for key, kept, pairs in (("rates_together", t.get("pt_kept", 0), t.get("pt", 0)),
                             ("rates_apart", t.get("pa_kept", 0), t.get("pa", 0)),
                             ("rates_agreement", t.get("pt_kept", 0) + t.get("pa_kept", 0),
                              t.get("pt", 0) + t.get("pa", 0))):
        if pairs:
            t[key] = [kept / pairs]
    d["mixed"] = []
    for i, note in enumerate(notes):
        members = [n for n in note.get("thoughts") or [] if n in thoughts]
        letters = {letter(thoughts[n]["note"]) for n in members if not thoughts[n].get("also")}
        if len(letters) >= 2:
            d["mixed"].append({"note": keys[i], "folder": note.get("folder"),
                               "thoughts": [(n, thoughts[n]["note"]) for n in members]})
    t["mixed"] = len(d["mixed"])
    by_label = defaultdict(list)
    for n in written:
        by_label[thoughts[n]["note"]].append(n)
    multi = [lab for lab, ns in by_label.items() if len(ns) >= 2]
    t["labels_multi"] = len(multi)
    t["labels_split"] = sum(1 for lab in multi
                            if len({i for n in by_label[lab] for i in holders[n]}) > 1)

    # Facts.
    d["facts"] = []
    for f in session["facts"]:
        n = f["n"]
        if n not in thoughts:
            continue
        own = holders.get(n)
        if not own:
            status, key = "lost_unwritten", "f_unwritten"
        elif any(has_any(texts[i], f["any"]) for i in own):
            status, key = "kept", "f_kept"
        elif any(has_any(texts[i], f["any"]) for i in range(len(notes)) if i not in own):
            status, key = "kept_elsewhere", "f_else"
        else:
            status, key = "lost", "f_lost"
        bump(t, "facts")
        bump(t, key)
        d["facts"].append({"n": n, "any": list(f["any"]), "status": status})

    # Forbidden and warning phrases.
    d["hits"] = []
    for i in range(len(notes)):
        for phrase in session.get("never") or []:
            if has_phrase(texts[i], phrase):
                d["hits"].append({"note": keys[i], "phrase": phrase, "type": "never"})
        for phrase in WARNING_PHRASES:
            if has_phrase(texts[i], phrase):
                d["hits"].append({"note": keys[i], "phrase": phrase, "type": "warning"})
    t["never_hits"] = sum(1 for h in d["hits"] if h["type"] == "never")
    t["warn_hits"] = sum(1 for h in d["hits"] if h["type"] == "warning")

    # Form.
    pool = [x["text"] for x in session["thoughts"]]
    ratios = []
    for i, note in enumerate(notes):
        f = note_form(texts[i])
        if f["title"] is None:
            bump(t, "untitled")
        else:
            bump(t, "titled")
            bump(t, "title_words", f["title_words"])
            bump(t, "title_over6", int(f["title_words"] > LONG_TITLE_WORDS))
            bump(t, "catch_all", int(f["catch_all"]))
        for key, value in (("headings", f["headings"]), ("single_headings", f["single_headings"]),
                           ("bullets", f["bullets"]), ("multi_bullets", f["multi_bullets"]),
                           ("filler_hits", f["filler_hits"]), ("need_bullets", f["need_bullets"]),
                           ("think_bullets", f["think_bullets"])):
            bump(t, key, value)
        bump(t, "numw_notes", len(NUMBER_WORDS.findall(texts[i])))
        bump(t, "words_notes", words(texts[i]))
        copied, grams = copied_share(texts[i], pool)
        bump(t, "grams_copied", copied)
        bump(t, "grams", grams)
        members = []
        for n in note.get("thoughts") or []:
            if n in thoughts and n not in members:
                members.append(n)
        spoken = sum(words(thoughts[n]["text"]) for n in members)
        if spoken:
            bump(t, "ratio_num", words(texts[i]))
            bump(t, "ratio_den", spoken)
            ratios.append(words(texts[i]) / spoken)
    if ratios:
        t["ratios"] = ratios
    for n in written:
        bump(t, "numw_thoughts", len(NUMBER_WORDS.findall(thoughts[n]["text"])))
        bump(t, "words_thoughts", words(thoughts[n]["text"]))

    # Cost.
    runs = [r for r in (result.get("runs") or []) if isinstance(r, dict)]
    per_off, per_on = defaultdict(float), defaultdict(float)
    sess_off = sess_on = turn_ms = 0.0
    reasons = Counter()
    kinds = Counter()
    for r in runs:
        turns = [x for x in (r.get("turns") or []) if isinstance(x, dict)]
        off = phone_seconds(turns, READ_OFF_SCREEN, WRITE_OFF_SCREEN)
        on = phone_seconds(turns, READ_ON_SCREEN, WRITE_ON_SCREEN)
        t.setdefault("run_off", []).append(off)
        t.setdefault("run_on", []).append(on)
        sess_off += off
        sess_on += on
        bump(t, "runs")
        bump(t, "turns", len(turns))
        for x in turns:
            bump(t, "prompt", x.get("promptTokens") or 0)
            bump(t, "reused", x.get("reusedPromptTokens") or 0)
            bump(t, "output", x.get("outputTokens") or 0)
            turn_ms += x.get("ms") or 0
        members = [n for n in (r.get("thoughts") or []) if isinstance(n, int)]
        for n in members:
            per_off[n] += off / len(members)
            per_on[n] += on / len(members)
        for rej in r.get("rejections") or []:
            if isinstance(rej, dict):
                kind = str(rej.get("kind"))
                kinds[kind] += 1
                reasons[(kind, str(rej.get("reason") or "")[:40])] += 1
    if runs:
        t["sess_off"] = [sess_off]
        t["sess_on"] = [sess_on]
        t["thought_off"] = list(per_off.values())
        t["thought_on"] = list(per_on.values())
    seconds = result.get("seconds")
    t["mac"] = float(seconds) if isinstance(seconds, (int, float)) else turn_ms / 1000.0
    t["rejected"] = sum(kinds.values())
    if kinds:
        t["rej_kind"] = kinds
        t["reasons"] = reasons
    d.update(runs=len(runs), phone_off=sess_off, phone_on=sess_on, mac=t["mac"],
             turns=t.get("turns", 0), prompt=t.get("prompt", 0), reused=t.get("reused", 0),
             output=t.get("output", 0))
    return t, d


# ----------------------------------------------------------------------------------------------
# Derived numbers of a tally

COUNT_KEYS = [
    "sessions", "runs", "thoughts", "written", "unfiled", "unwritten", "folder_ok",
    "folder_top_ok", "pt", "pt_kept", "pa", "pa_kept", "pe", "notes", "mixed", "labels_multi",
    "labels_split", "facts", "f_kept", "f_else", "f_lost", "f_unwritten", "never_hits",
    "warn_hits", "titled", "untitled", "title_words", "title_over6", "catch_all", "headings",
    "single_headings", "bullets", "multi_bullets", "filler_hits", "need_bullets", "think_bullets",
    "numw_notes", "words_notes", "numw_thoughts", "words_thoughts", "grams", "grams_copied",
    "ratio_num", "ratio_den", "turns", "prompt", "reused", "output", "mac", "rejected",
]


def derive(t):
    """Counts, rates and spreads of a tally, all plain numbers (or None) for JSON."""
    m = {k: t.get(k, 0) for k in COUNT_KEYS}
    m["written_rate"] = rate(m["written"], m["thoughts"])
    m["folder_acc"] = rate(m["folder_ok"], m["written"])
    m["top_acc"] = rate(m["folder_top_ok"], m["written"])
    m["kept_together"] = rate(m["pt_kept"], m["pt"])
    m["kept_apart"] = rate(m["pa_kept"], m["pa"])
    m["pair_agreement"] = rate(m["pt_kept"] + m["pa_kept"], m["pt"] + m["pa"])
    for key, name in (("rates_together", "kept_together"), ("rates_apart", "kept_apart"),
                      ("rates_agreement", "pair_agreement")):
        rates = t.get(key) or []
        m[name + "_per_session"] = sum(rates) / len(rates) if rates else None
        m[name + "_sessions"] = len(rates)
    m["mixed_share"] = rate(m["mixed"], m["notes"])
    for key in ("f_kept", "f_else", "f_lost", "f_unwritten"):
        m[key + "_rate"] = rate(m[key], m["facts"])
    m["title_words_mean"] = rate(m["title_words"], m["titled"])
    m["title_over6_share"] = rate(m["title_over6"], m["titled"])
    m["catch_all_share"] = rate(m["catch_all"], m["titled"])
    m["headings_per_note"] = rate(m["headings"], m["notes"])
    m["single_headings_share"] = rate(m["single_headings"], m["headings"])
    m["multi_bullets_share"] = rate(m["multi_bullets"], m["bullets"])
    m["need_bullets_share"] = rate(m["need_bullets"], m["bullets"])
    m["think_bullets_share"] = rate(m["think_bullets"], m["bullets"])
    m["filler_per_note"] = rate(m["filler_hits"], m["notes"])
    m["numw_notes_per100"] = None if not m["words_notes"] else 100.0 * m["numw_notes"] / m["words_notes"]
    m["numw_thoughts_per100"] = (None if not m["words_thoughts"]
                                 else 100.0 * m["numw_thoughts"] / m["words_thoughts"])
    m["copied"] = rate(m["grams_copied"], m["grams"])
    m["length_ratio"] = rate(m["ratio_num"], m["ratio_den"])
    ratios = t.get("ratios") or []
    m["length_ratio_mean"] = sum(ratios) / len(ratios) if ratios else None
    m["mac_per_session"] = rate(m["mac"], m["sessions"])
    for key in ("run_off", "run_on", "thought_off", "thought_on", "sess_off", "sess_on"):
        m[key] = spread(t.get(key) or [])
    m["rejected_by_kind"] = dict(t.get("rej_kind") or {})
    return m


# ----------------------------------------------------------------------------------------------
# Formatting


def pct(x):
    return "-" if x is None else "%.1f%%" % (100.0 * x)


def num(x, digits=2):
    return "-" if x is None else "%.*f" % (digits, x)


def share_text(a, b):
    return "-" if not b else "%s (%d/%d)" % (pct(a / b), a, b)


def session_mean_text(mean, sessions):
    return "-" if mean is None else "%s (%d session%s)" % (pct(mean), sessions,
                                                           "" if sessions == 1 else "s")


def spread_text(s):
    if s is None:
        return "-"
    return "mean %.1f, median %.1f, p90 %.1f" % (s["mean"], s["median"], s["p90"])


def md_table(header, rows):
    def cell(c):
        return str(c).replace("|", "\\|").replace("\n", " ")
    grid = [[cell(c) for c in header]] + [[cell(c) for c in r] for r in rows]
    widths = [max(len(r[i]) for r in grid) for i in range(len(header))]
    lines = []
    for k, r in enumerate(grid):
        lines.append("| " + " | ".join(c.ljust(w) for c, w in zip(r, widths)) + " |")
        if k == 0:
            lines.append("|" + "|".join("-" * (w + 2) for w in widths) + "|")
    return lines


def headline_rows(m):
    """The headline metrics as (label, text, value, unit); unit is pct, count or num."""
    rows = []

    def add(label, text, value, unit):
        rows.append((label, text, value, unit))

    def share(label, a, b):
        add(label, share_text(a, b), rate(a, b), "pct")

    def spreadrow(label, key):
        s = m[key]
        add(label, spread_text(s), None if s is None else s["mean"], "num")

    add("Sessions scored", str(m["sessions"]), m["sessions"], "count")
    share("Thoughts written", m["written"], m["thoughts"])
    add("Thoughts unfiled", str(m["unfiled"]), m["unfiled"], "count")
    add("Thoughts unwritten", str(m["unwritten"]), m["unwritten"], "count")
    kinds = ", ".join("%s %d" % (k, v) for k, v in sorted(m["rejected_by_kind"].items()))
    add("Rejected replies", "%d%s" % (m["rejected"], " (%s)" % kinds if kinds else ""),
        m["rejected"], "count")
    share("Folder accuracy", m["folder_ok"], m["written"])
    share("Top-level folder accuracy", m["folder_top_ok"], m["written"])
    share("Kept together", m["pt_kept"], m["pt"])
    share("Kept apart", m["pa_kept"], m["pa"])
    share("Pair agreement", m["pt_kept"] + m["pa_kept"], m["pt"] + m["pa"])
    for label, name in (("Kept together, per session", "kept_together"),
                        ("Kept apart, per session", "kept_apart"),
                        ("Pair agreement, per session", "pair_agreement")):
        add(label, session_mean_text(m[name + "_per_session"], m[name + "_sessions"]),
            m[name + "_per_session"], "pct")
    share("Mixed notes (share of notes)", m["mixed"], m["notes"])
    add("Labels split over several notes",
        "%d of %d labels with two or more written thoughts" % (m["labels_split"], m["labels_multi"]),
        m["labels_split"], "count")
    share("Facts kept", m["f_kept"], m["facts"])
    share("Facts kept elsewhere", m["f_else"], m["facts"])
    share("Facts lost", m["f_lost"], m["facts"])
    share("Facts lost, thought unwritten", m["f_unwritten"], m["facts"])
    add("Forbidden (never) phrases found", str(m["never_hits"]), m["never_hits"], "count")
    add("Warning phrases found", str(m["warn_hits"]), m["warn_hits"], "count")
    add("Notes without a title", share_text(m["untitled"], m["notes"]), m["untitled"], "count")
    add("Title length in words, mean", num(m["title_words_mean"]), m["title_words_mean"], "num")
    share("Titles over %d words" % LONG_TITLE_WORDS, m["title_over6"], m["titled"])
    share("Catch-all titles", m["catch_all"], m["titled"])
    add("Headings per note", num(m["headings_per_note"]), m["headings_per_note"], "num")
    share("Headings with exactly one bullet", m["single_headings"], m["headings"])
    share("Bullets with two or more sentence ends", m["multi_bullets"], m["bullets"])
    add("Filler hits", "%d (%s per note)" % (m["filler_hits"], num(m["filler_per_note"])),
        m["filler_hits"], "count")
    share("Bullets starting with I need to", m["need_bullets"], m["bullets"])
    share("Bullets starting with I think", m["think_bullets"], m["bullets"])
    add("Number words per 100 words, notes", num(m["numw_notes_per100"]), m["numw_notes_per100"], "num")
    add("Number words per 100 words, thoughts", num(m["numw_thoughts_per100"]),
        m["numw_thoughts_per100"], "num")
    share("Copied (word 5-grams of the notes found in the thoughts)", m["grams_copied"], m["grams"])
    add("Length ratio (note words / thought words)",
        "%s (mean per note %s)" % (num(m["length_ratio"]), num(m["length_ratio_mean"])),
        m["length_ratio"], "num")
    add("Turns", "%d in %d runs" % (m["turns"], m["runs"]), m["turns"], "count")
    add("Prompt tokens", str(m["prompt"]), m["prompt"], "count")
    add("Reused prompt tokens", str(m["reused"]), m["reused"], "count")
    add("Output tokens", str(m["output"]), m["output"], "count")
    add("Mac seconds", "%.1f (%s per session)" % (m["mac"], num(m["mac_per_session"], 1)),
        m["mac"], "num")
    spreadrow("Phone seconds per run, off screen", "run_off")
    spreadrow("Phone seconds per run, on screen", "run_on")
    spreadrow("Phone seconds per thought, off screen", "thought_off")
    spreadrow("Phone seconds per thought, on screen", "thought_on")
    spreadrow("Phone seconds per session, off screen", "sess_off")
    spreadrow("Phone seconds per session, on screen", "sess_on")
    return rows


def diff_text(a, b, unit):
    if a is None or b is None:
        return "-"
    d = a - b
    if unit == "pct":
        return "%+.1f pp" % (100.0 * d)
    if unit == "count":
        return "%+d" % d
    return "%+.2f" % d


BREAKDOWN_COLUMNS = [
    ("sessions", lambda m: str(m["sessions"])),
    ("thoughts", lambda m: str(m["thoughts"])),
    ("written", lambda m: pct(m["written_rate"])),
    ("folder", lambda m: pct(m["folder_acc"])),
    ("top-level", lambda m: pct(m["top_acc"])),
    ("together", lambda m: pct(m["kept_together"])),
    ("apart", lambda m: pct(m["kept_apart"])),
    ("agreement", lambda m: pct(m["pair_agreement"])),
    ("mixed notes", lambda m: pct(m["mixed_share"])),
    ("facts kept", lambda m: pct(m["f_kept_rate"])),
    ("elsewhere", lambda m: pct(m["f_else_rate"])),
    ("lost", lambda m: pct(m["f_lost_rate"])),
    ("lost unwritten", lambda m: pct(m["f_unwritten_rate"])),
    ("never", lambda m: str(m["never_hits"])),
    ("warnings", lambda m: str(m["warn_hits"])),
    ("rejected", lambda m: str(m["rejected"])),
    ("no title", lambda m: str(m["untitled"])),
    ("copied", lambda m: pct(m["copied"])),
    ("phone s/session off", lambda m: "-" if m["sess_off"] is None else "%.1f" % m["sess_off"]["mean"]),
]


def breakdown_table(first_header, groups):
    rows = [[key] + [fn(m) for _, fn in BREAKDOWN_COLUMNS] for key, m in groups]
    return md_table([first_header] + [h for h, _ in BREAKDOWN_COLUMNS], rows)


# ----------------------------------------------------------------------------------------------
# Running over the corpus


def load_run(out_dir, sessions, speakers):
    """Scores every session that has an output file: (records, not-run ids, unreadable, settings)."""
    records, not_run, unreadable = [], [], []
    settings = {"profile": set(), "mode": set(), "model": set()}
    for s in sessions:
        path = os.path.join(out_dir, s["id"] + ".json")
        if not os.path.isfile(path):
            not_run.append(s["id"])
            continue
        try:
            with open(path, encoding="utf-8") as f:
                result = json.load(f)
            if not isinstance(result, dict):
                raise ValueError("not a JSON object")
            t, d = score_session(s, result)
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as e:
            unreadable.append("%s: %s" % (s["id"], e))
            not_run.append(s["id"])
            continue
        for key in settings:
            if isinstance(result.get(key), str):
                settings[key].add(result[key])
        speaker = speakers.get(s["speaker"]) or {}
        records.append({"id": s["id"], "group": s["group"], "speaker": s["speaker"],
                        "fkind": folder_kind(speaker), "session": s, "result": result,
                        "tally": t, "detail": d, "m": derive(t)})
    return records, not_run, unreadable, settings


def grouped(records, field):
    keys = sorted({r[field] for r in records})
    if field == "fkind":
        keys.sort(key=lambda k: (FOLDER_KIND_ORDER.index(k) if k in FOLDER_KIND_ORDER else 99, k))
    return [(k, derive(total(r["tally"] for r in records if r[field] == k))) for k in keys]


def lost_count(r):
    return sum(1 for f in r["detail"]["facts"] if f["status"] in ("lost", "lost_unwritten"))


def spellings_text(spellings):
    return " / ".join('"%s"' % s for s in spellings)


def reason_rows(overall_tally):
    reasons = overall_tally.get("reasons") or Counter()
    return sorted(reasons.items(), key=lambda kv: (-kv[1], kv[0]))


def build_report(args, records, not_run, unreadable, settings, group_of, other=None):
    overall = derive(total(r["tally"] for r in records))
    tally_all = total(r["tally"] for r in records)
    out = ["# Synthesis lab report: %s" % os.path.basename(os.path.normpath(args.run)), ""]
    out.append("Corpus `%s`, split `%s`. Profile %s, mode %s, model %s." % (
        args.corpus, args.split, ", ".join(sorted(settings["profile"])) or "?",
        ", ".join(sorted(settings["mode"])) or "?", ", ".join(sorted(settings["model"])) or "?"))
    out.append("Sessions scored: %d. Not run: %d%s." % (
        len(records), len(not_run), "" if not not_run else " (%s)" % ", ".join(
            "%s %d" % (g, c) for g, c in sorted(Counter(group_of[i] for i in not_run).items()))))
    if unreadable:
        out.append("Unreadable output files: %s." % "; ".join(unreadable))
    if "qwen3_4b" not in settings["profile"] and settings["profile"]:
        out.append("The phone-time estimates hold for Qwen3 4B only; this run used another profile.")
    out += ["", "## Headline", ""]
    out += md_table(["metric", "value"], [(l, t) for l, t, _, _ in headline_rows(overall)])
    if other is not None:
        out += other
    for title, field, first in (("By group", "group", "group"), ("By speaker", "speaker", "speaker"),
                                ("By kind of folder list", "fkind", "folders")):
        out += ["", "## %s" % title, ""]
        out += breakdown_table(first, grouped(records, field))
    reasons = reason_rows(tally_all)
    out += ["", "## Rejected replies by kind and reason (first 40 characters)", ""]
    if reasons:
        out += md_table(["kind", "reason", "count"],
                        [(k, r, c) for (k, r), c in reasons[:MAX_REASONS]])
        if len(reasons) > MAX_REASONS:
            out.append("")
            out.append("... and %d more reasons." % (len(reasons) - MAX_REASONS))
    else:
        out.append("none")

    out += ["", "## Sessions with an unfiled or unwritten thought", ""]
    rows = [r for r in records if r["detail"]["unfiled"] or r["detail"]["unwritten"]]
    out += ["- %s (%s, %s): unfiled %s, unwritten %s" % (
        r["id"], r["group"], r["speaker"], r["detail"]["unfiled"], r["detail"]["unwritten"])
        for r in rows] or ["none"]

    out += ["", "## Sessions with a mixed note", ""]
    lines = []
    for r in records:
        for mixed in r["detail"]["mixed"]:
            lines.append("- %s: note %s (%s) holds %s" % (
                r["id"], mixed["note"], mixed["folder"],
                ", ".join("%d [%s]" % (n, lab) for n, lab in mixed["thoughts"])))
    out += lines or ["none"]

    out += ["", "## The %d sessions with the most lost facts" % TOP_LOST, ""]
    lines = []
    for r in sorted(records, key=lambda r: (-lost_count(r), r["id"]))[:TOP_LOST]:
        if not lost_count(r):
            break
        facts = [f for f in r["detail"]["facts"] if f["status"] in ("lost", "lost_unwritten")]
        lines.append("- %s (%s, %s): %d lost (%d of them in unwritten thoughts): %s" % (
            r["id"], r["group"], r["speaker"], len(facts),
            sum(1 for f in facts if f["status"] == "lost_unwritten"),
            "; ".join("thought %d %s" % (f["n"], spellings_text(f["any"])) for f in facts)))
    out += lines or ["none"]

    out += ["", "## Forbidden and warning phrases found in notes", ""]
    lines = []
    for r in records:
        for h in r["detail"]["hits"]:
            lines.append("- %s: note %s has the %s phrase \"%s\"" % (
                r["id"], h["note"], "forbidden" if h["type"] == "never" else "warning", h["phrase"]))
    out += lines or ["none"]

    out += ["", "## The %d most expensive sessions (estimated phone seconds, off screen)" % TOP_COSTLY, ""]
    costly = sorted(records, key=lambda r: (-r["detail"]["phone_off"], r["id"]))[:TOP_COSTLY]
    out += md_table(
        ["session", "group", "thoughts", "runs", "turns", "prompt", "reused", "output",
         "phone s off", "phone s on", "mac s"],
        [(r["id"], r["group"], r["m"]["thoughts"], r["detail"]["runs"], r["detail"]["turns"],
          r["detail"]["prompt"], r["detail"]["reused"], r["detail"]["output"],
          "%.1f" % r["detail"]["phone_off"], "%.1f" % r["detail"]["phone_on"],
          "%.1f" % r["detail"]["mac"]) for r in costly]) if costly else ["none"]
    return "\n".join(out) + "\n"


def compare_section(run_name, other_name, records, other_records):
    ids = {r["id"] for r in records} & {r["id"] for r in other_records}
    mine = [r for r in records if r["id"] in ids]
    theirs = [r for r in other_records if r["id"] in ids]
    rows_a = headline_rows(derive(total(r["tally"] for r in mine)))
    rows_b = headline_rows(derive(total(r["tally"] for r in theirs)))
    out = ["", "## Comparison with %s" % other_name, ""]
    out.append("Sessions scored in both runs: %d (this run %d, other %d). Difference = %s minus %s; "
               "percentages in points." % (len(ids), len(records), len(other_records),
                                           run_name, other_name))
    out.append("")
    out += md_table(["metric", run_name, other_name, "difference"],
                    [(la, ta, tb, diff_text(va, vb, unit))
                     for (la, ta, va, unit), (_, tb, vb, _) in zip(rows_a, rows_b)])
    other_by_id = {r["id"]: r for r in theirs}
    differing = []
    for r in mine:
        o = other_by_id[r["id"]]
        a = (lost_count(r), len(r["detail"]["mixed"]))
        b = (lost_count(o), len(o["detail"]["mixed"]))
        if a != b:
            differing.append((r["id"], r["group"], a, b))
    out += ["", "### Sessions whose lost facts or mixed notes differ", ""]
    if differing:
        out += md_table(["session", "group", "lost facts " + run_name, "lost facts " + other_name,
                         "mixed notes " + run_name, "mixed notes " + other_name],
                        [(i, g, a[0], b[0], a[1], b[1]) for i, g, a, b in differing])
    else:
        out.append("none")
    return out


def metrics_json(args, records, not_run, unreadable, settings):
    def grouped_json(field):
        return {k: m for k, m in grouped(records, field)}
    tally_all = total(r["tally"] for r in records)
    return {
        "run": args.run, "corpus": args.corpus, "split": args.split,
        "settings": {k: sorted(v) for k, v in settings.items()},
        "sessions_scored": len(records), "not_run": not_run, "unreadable": unreadable,
        "overall": derive(tally_all),
        "by_group": grouped_json("group"),
        "by_speaker": grouped_json("speaker"),
        "by_folder_kind": grouped_json("fkind"),
        "rejection_reasons": [{"kind": k, "reason": r, "count": c}
                              for (k, r), c in reason_rows(tally_all)],
        "sessions": {r["id"]: dict(r["m"], group=r["group"], speaker=r["speaker"],
                                   folder_kind=r["fkind"], lost_facts=lost_count(r),
                                   mixed_notes=len(r["detail"]["mixed"]))
                     for r in records},
    }


# ----------------------------------------------------------------------------------------------
# --notes ID


def print_notes(record):
    s, result, d = record["session"], record["result"], record["detail"]
    print("session %s (group %s, speaker %s)" % (s["id"], s["group"], s["speaker"]))
    print("about: %s" % s["about"])
    print("watch: %s" % s["watch"])
    print("\nTHOUGHTS")
    for t in s["thoughts"]:
        also = " also %s" % ",".join(t["also"]) if t.get("also") else ""
        print("%d [%s] %s%s (%s, at %ss): %s" % (t["n"], " | ".join(t["folder"]), t["note"], also,
                                                  t["kind"], t["at"], t["text"]))
    print("\nNOTES")
    for i, note in enumerate(result.get("notes") or []):
        print("note %s | folder: %s | thoughts: %s" % (
            note.get("key", "#%d" % (i + 1)), note.get("folder"),
            ", ".join(str(n) for n in note.get("thoughts") or [])))
        print(note.get("text", ""))
        print()
    print("unfiled: %s   unwritten: %s" % (d["unfiled"], d["unwritten"]))
    print("\nSCORES")
    m = record["m"]
    for label, text, _, _ in headline_rows(m)[1:]:
        print("%s: %s" % (label, text))
    for f in d["facts"]:
        print("fact of thought %d %s: %s" % (f["n"], spellings_text(f["any"]), f["status"]))
    for mixed in d["mixed"]:
        print("mixed note %s: %s" % (mixed["note"], ", ".join(
            "%d [%s]" % (n, lab) for n, lab in mixed["thoughts"])))
    for h in d["hits"]:
        print("%s phrase found in note %s: %s" % (h["type"], h["note"], h["phrase"]))
    print("phone seconds, off screen %.1f, on screen %.1f; mac seconds %.1f"
          % (d["phone_off"], d["phone_on"], d["mac"]))


# ----------------------------------------------------------------------------------------------


def apply_split(sessions, corpus_dir, which):
    if which == "all":
        return sessions
    path = os.path.join(corpus_dir, "split.json")
    try:
        with open(path, encoding="utf-8") as f:
            held = set(json.load(f)["held"])
    except (OSError, ValueError, KeyError, TypeError):
        raise SystemExit("error: cannot read %s (make it with make_split.py)" % path)
    return [s for s in sessions if (s["id"] in held) == (which == "held")]


def main(argv=None):
    ap = argparse.ArgumentParser(description="Scores one run of the synthesis lab against the corpus.")
    ap.add_argument("--run", required=True, help="output folder of the runner")
    ap.add_argument("--corpus", default=lint.DEFAULT_CORPUS)
    ap.add_argument("--split", choices=("tune", "held", "all"), default="all")
    ap.add_argument("--compare", help="a second output folder to compare with")
    ap.add_argument("--notes", metavar="ID", help="print one session's thoughts, notes and scores")
    args = ap.parse_args(argv)
    if not os.path.isfile(os.path.join(args.corpus, "speakers.json")):
        print("error: %s has no speakers.json" % args.corpus, file=sys.stderr)
        return 2
    speakers = lint.load_speakers(args.corpus)
    sessions, skipped = lint.load_sessions(args.corpus)
    if skipped:
        print("warning: %d corpus session(s) with problems left out; run lint.py" % skipped,
              file=sys.stderr)
    sessions.sort(key=lambda s: s["id"])
    if args.notes:
        chosen = [s for s in sessions if s["id"] == args.notes]
        records, _, unreadable, _ = load_run(args.run, chosen, speakers)
        if not records:
            print("error: no readable output for %s in %s %s" % (args.notes, args.run, unreadable),
                  file=sys.stderr)
            return 1
        print_notes(records[0])
        return 0
    sessions = apply_split(sessions, args.corpus, args.split)
    group_of = {s["id"]: s["group"] for s in sessions}
    records, not_run, unreadable, settings = load_run(args.run, sessions, speakers)
    if not records:
        print("error: none of the %d sessions has an output file in %s" % (len(sessions), args.run),
              file=sys.stderr)
        return 1
    other_section = None
    if args.compare:
        other, _, _, _ = load_run(args.compare, sessions, speakers)
        other_section = compare_section(os.path.basename(os.path.normpath(args.run)),
                                        os.path.basename(os.path.normpath(args.compare)),
                                        records, other)
    report = build_report(args, records, not_run, unreadable, settings, group_of,
                          other_section)
    with open(os.path.join(args.run, "_report.md"), "w", encoding="utf-8") as f:
        f.write(report)
    with open(os.path.join(args.run, "_metrics.json"), "w", encoding="utf-8") as f:
        json.dump(metrics_json(args, records, not_run, unreadable, settings), f, indent=2,
                  ensure_ascii=False)
        f.write("\n")
    overall = derive(total(r["tally"] for r in records))
    print("Sessions scored: %d, not run: %d (split %s)" % (len(records), len(not_run), args.split))
    print()
    print("\n".join(md_table(["metric", "value"],
                             [(l, t) for l, t, _, _ in headline_rows(overall)])))
    print("\nReport: %s\nMetrics: %s" % (os.path.join(args.run, "_report.md"),
                                          os.path.join(args.run, "_metrics.json")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
