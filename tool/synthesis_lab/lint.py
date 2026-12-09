#!/usr/bin/env python3
"""Linter of the synthesis lab corpus (tool/synthesis_lab/corpus/SPEC.md, Section 8).

    python3 tool/synthesis_lab/lint.py [--corpus DIR] [--runs] [files...]

Prints one line `PROBLEM <id>: <text>` for each problem, then a table per file and in total, and
with --runs the runs that replay mode would make for each session (README Section 3). Exit code 1
when any problem is found. Files named on the command line are the ones that are checked; the
other files of the corpus are still read so that ids and thought texts are unique corpus-wide.
"""
import argparse
import datetime
import glob
import json
import os
import re
import statistics
import sys
from collections import defaultdict

from labtext import has_phrase, norm, words

DEFAULT_CORPUS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "corpus")
DEFAULT_FOLDERS = ["Work", "Personal", "Journal", "Uncategorized"]

REQUIRED_FIELDS = ("id", "group", "speaker", "start", "about", "watch", "thoughts", "facts")
TEXT_FIELDS = ("id", "group", "speaker", "start", "about", "watch")
THOUGHT_FIELDS = ("n", "at", "kind", "text", "folder", "note")
ID_PATTERN = re.compile(r"[a-z]{3}-[0-9]{3}")
LABEL_PATTERN = re.compile(r"[A-Z][0-9]?")
START_FORMAT = "%Y-%m-%dT%H:%M:%S"

VOICE_WORDS_PER_SECOND = 3.5
TYPED_SECONDS = 2
SITTING_GAP_SECONDS = 45 * 60
SITTING_SPAN_SECONDS = 2 * 60 * 60
# Thoughts of this many characters or fewer (after norm) may occur twice ("Buy milk.").
SHORT_TEXT_CHARS = 12

# The scenes the app's own prompts use as worked examples; a thought holding all the words of one
# of these entries is rejected.
EXAMPLE_SCENES = [
    ("Daniel and contract", ("Daniel", "contract")),
    ("Park Street", ("Park Street",)),
    ("Dev and release", ("Dev", "release")),
    ("stamps and letter", ("stamps", "letter")),
    ("login button", ("login button",)),
]

# The app's default triggers (README Section 3): thoughts, seconds, seconds.
REPLAY_COUNT = 3
REPLAY_SETTLE = 20
REPLAY_QUIET = 900


def is_int(x):
    return isinstance(x, int) and not isinstance(x, bool)


def is_whole(x):
    return is_int(x) or (isinstance(x, float) and x.is_integer())


def is_text_list(x, non_empty=False):
    return isinstance(x, list) and all(isinstance(i, str) for i in x) and (bool(x) or not non_empty)


def letter(label):
    """The letter of a grouping label (`A1` -> `A`)."""
    return label[:1]


# ----------------------------------------------------------------------------------------------
# Reading the corpus


def load_speakers(corpus_dir):
    with open(os.path.join(corpus_dir, "speakers.json"), encoding="utf-8") as f:
        return json.load(f)


def folder_names(speaker):
    """The folder names of a speaker; `"default"` is the app's four standard folders."""
    folders = speaker.get("folders") if isinstance(speaker, dict) else None
    if folders == "default":
        return list(DEFAULT_FOLDERS)
    if isinstance(folders, list):
        return [f["name"] for f in folders if isinstance(f, dict) and isinstance(f.get("name"), str)]
    return []


def session_files(corpus_dir):
    return sorted(glob.glob(os.path.join(corpus_dir, "sessions", "*.json")))


def read_file(path):
    """The items of one session file: (list or None, [problem text])."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except OSError as e:
        return None, ["cannot read the file: %s" % e]
    except ValueError as e:  # includes json.JSONDecodeError and UnicodeDecodeError
        return None, ["invalid JSON: %s" % e]
    if not isinstance(data, list):
        return None, ["the file must hold one JSON array of sessions"]
    return data, []


def load_sessions(corpus_dir):
    """Every well-formed session of the corpus, for check.py: (sessions, number left out)."""
    sessions, skipped = [], 0
    for path in session_files(corpus_dir):
        items, problems = read_file(path)
        if items is None:
            skipped += 1
            continue
        for item in items:
            if shape_problems(item):
                skipped += 1
            else:
                sessions.append(item)
    return sessions, skipped


# ----------------------------------------------------------------------------------------------
# Checks of one session


def thought_shape_problems(t, k):
    where = "thought %d" % k
    if not isinstance(t, dict):
        return ["%s is not a JSON object" % where]
    out = []
    for f in THOUGHT_FIELDS:
        if f not in t:
            out.append("%s: required field %s is missing" % (where, f))
    if "n" in t and not is_int(t["n"]):
        out.append("%s: n must be a whole number" % where)
    if "at" in t and not is_whole(t["at"]):
        out.append("%s: at must be a whole number of seconds" % where)
    for f in ("kind", "text", "note"):
        if f in t and not isinstance(t[f], str):
            out.append("%s: %s must be a string" % (where, f))
    if "folder" in t and not is_text_list(t["folder"], non_empty=True):
        out.append("%s: folder must be a non-empty list of folder names" % where)
    if "also" in t and not is_text_list(t["also"]):
        out.append("%s: also must be a list of labels" % where)
    return out


def shape_problems(s):
    """Missing fields and wrong field types of one session; [] when it is well formed."""
    if not isinstance(s, dict):
        return ["is not a JSON object"]
    out = []
    for f in REQUIRED_FIELDS:
        if f not in s:
            out.append("required field %s is missing" % f)
    for f in TEXT_FIELDS:
        if f in s:
            if not isinstance(s[f], str):
                out.append("%s must be a string" % f)
            elif not s[f].strip():
                out.append("required field %s is empty" % f)
    start = s.get("start")
    if isinstance(start, str) and start.strip():
        try:
            datetime.datetime.strptime(start, START_FORMAT)
        except ValueError:
            out.append('start "%s" is not a local date and time like 2026-10-13T18:05:00' % start)
    if "thoughts" in s:
        if not isinstance(s["thoughts"], list):
            out.append("thoughts must be a list")
        elif not s["thoughts"]:
            out.append("thoughts is empty")
        else:
            for k, t in enumerate(s["thoughts"], 1):
                out.extend(thought_shape_problems(t, k))
    if "facts" in s:
        if not isinstance(s["facts"], list):
            out.append("facts must be a list")
        else:
            for k, f in enumerate(s["facts"], 1):
                if not isinstance(f, dict):
                    out.append("fact %d is not a JSON object" % k)
                    continue
                if not is_int(f.get("n")):
                    out.append("fact %d: n must be a whole number" % k)
                if not is_text_list(f.get("any"), non_empty=True):
                    out.append("fact %d: any must be a non-empty list of spellings" % k)
    if "never" in s and not is_text_list(s["never"]):
        out.append("never must be a list of phrases")
    return out


def content_problems(s, speakers):
    """What SPEC.md Section 8 asks of a well-formed session (without the corpus-wide checks)."""
    out = []
    if not ID_PATTERN.fullmatch(s["id"]):
        out.append('id "%s" is not <3 lowercase letters>-<3 digits>' % s["id"])
    speaker = speakers.get(s["speaker"])
    allowed = None
    if speaker is None:
        out.append('unknown speaker "%s"' % s["speaker"])
    else:
        allowed = folder_names(speaker)
    thoughts = s["thoughts"]
    prev = None
    for k, t in enumerate(thoughts, 1):
        if t["n"] != k:
            out.append("thought %d has n=%s, expected n=%d" % (k, t["n"], k))
        if t["kind"] not in ("voice", "typed"):
            out.append('thought %d: kind "%s" is not voice or typed' % (k, t["kind"]))
        if allowed is not None:
            for name in t["folder"]:
                if name not in allowed:
                    out.append('thought %d: folder "%s" is not in the folder list of %s'
                               % (k, name, s["speaker"]))
        for label in [t["note"]] + t.get("also", []):
            if not LABEL_PATTERN.fullmatch(label):
                out.append('thought %d: label "%s" is not a capital letter with an optional digit'
                           % (k, label))
        if prev is not None:
            pk, pt = prev
            gap = t["at"] - pt["at"]
            if gap <= 0:
                out.append("thought %d: at %s does not come after at %s of thought %d"
                           % (k, t["at"], pt["at"], pk))
            elif pt["kind"] == "typed":
                if gap < TYPED_SECONDS:
                    out.append("thought %d starts %s s after typed thought %d, which needs %d s"
                               % (k, gap, pk, TYPED_SECONDS))
            else:
                count = words(pt["text"])
                if gap * VOICE_WORDS_PER_SECOND < count:
                    out.append("thought %d starts %s s after thought %d, which needs %.1f s "
                               "(%d words at %s words a second)"
                               % (k, gap, pk, count / VOICE_WORDS_PER_SECOND, count,
                                  VOICE_WORDS_PER_SECOND))
        prev = (k, t)
    # One sitting per label.
    by_label = defaultdict(list)
    for k, t in enumerate(thoughts, 1):
        by_label[t["note"]].append((int(t["at"]), k))
    for label, points in sorted(by_label.items()):
        if len(points) < 2:
            continue
        points.sort()
        widest = max((b[0] - a[0], a[1], b[1]) for a, b in zip(points, points[1:]))
        if widest[0] > SITTING_GAP_SECONDS:
            out.append('label "%s" is not one sitting: %d minutes between thoughts %d and %d '
                       '(more than 45)' % (label, widest[0] // 60, widest[1], widest[2]))
        span = points[-1][0] - points[0][0]
        if span >= SITTING_SPAN_SECONDS:
            out.append('label "%s" is not one sitting: %d minutes from thought %d to thought %d '
                       '(2 hours or more)' % (label, span // 60, points[0][1], points[-1][1]))
    # Facts.
    texts = {}
    for t in thoughts:
        texts.setdefault(t["n"], t["text"])
    for k, f in enumerate(s["facts"], 1):
        if f["n"] not in texts:
            out.append("fact %d names thought %s, which does not exist" % (k, f["n"]))
        elif not any(has_phrase(texts[f["n"]], sp) for sp in f["any"]):
            out.append("fact %d: none of %s occurs in the text of thought %s"
                       % (k, json.dumps(f["any"], ensure_ascii=False), f["n"]))
    for phrase in s.get("never", []):
        for k, f in enumerate(s["facts"], 1):
            if all(has_phrase(sp, phrase) for sp in f["any"]):
                out.append('never "%s" occurs in every spelling of fact %d (thought %s), so a note '
                           'that keeps the fact breaks it' % (phrase, k, f["n"]))
    for k, t in enumerate(thoughts, 1):
        for name, parts in EXAMPLE_SCENES:
            if all(has_phrase(t["text"], p) for p in parts):
                out.append('thought %d holds the forbidden example scene "%s"' % (k, name))
    return out


# ----------------------------------------------------------------------------------------------
# The corpus-wide check


class Entry:
    """One item of a session file: where it is and whether it is checked or only read."""

    def __init__(self, path, index, session, target):
        self.path, self.index, self.session, self.target = path, index, session, target

    def where(self):
        return "%s[%d]" % (os.path.basename(self.path), self.index + 1)

    def ident(self):
        s = self.session
        if isinstance(s, dict) and isinstance(s.get("id"), str) and s["id"].strip():
            return s["id"]
        return self.where()


class Result:
    def __init__(self):
        self.problems = []  # (id, text)
        self.files = []  # (path, [well-formed sessions]) of the checked files
        self.skipped = 0  # checked sessions left out of the tables because of their problems


def lint_corpus(corpus_dir, files=None):
    speakers = load_speakers(corpus_dir)
    corpus_files = session_files(corpus_dir)
    if files:
        targets = [os.path.abspath(f) for f in files]
        wanted = {os.path.realpath(p) for p in targets}
        context = [p for p in corpus_files if os.path.realpath(p) not in wanted]
    else:
        targets, context = corpus_files, []
    result = Result()
    entries = []
    for path, target in [(p, True) for p in targets] + [(p, False) for p in context]:
        items, problems = read_file(path)
        if target:
            result.files.append((path, []))
            for text in problems:
                result.problems.append((os.path.basename(path), text))
        for index, item in enumerate(items or []):
            entries.append(Entry(path, index, item, target))
    by_id = defaultdict(list)
    by_text = defaultdict(list)
    for e in entries:
        s = e.session
        if not isinstance(s, dict):
            continue
        if isinstance(s.get("id"), str):
            by_id[s["id"]].append(e)
        if isinstance(s.get("thoughts"), list):
            for k, t in enumerate(s["thoughts"], 1):
                if isinstance(t, dict) and isinstance(t.get("text"), str):
                    key = norm(t["text"])
                    if len(key) > SHORT_TEXT_CHARS:
                        by_text[key].append((e, k))
    sessions_of = dict(result.files)
    for e in entries:
        if not e.target:
            continue
        s = e.session
        messages = shape_problems(s)
        well_formed = not messages
        if well_formed:
            messages += content_problems(s, speakers)
        if isinstance(s, dict) and isinstance(s.get("id"), str) and len(by_id[s["id"]]) > 1:
            other = next(o for o in by_id[s["id"]] if o is not e)
            messages.append('id "%s" is used twice (also in %s)' % (s["id"], other.where()))
        if well_formed:
            for k, t in enumerate(s["thoughts"], 1):
                same = by_text.get(norm(t["text"]), [])
                if len(same) > 1:
                    o, ok = next(x for x in same if not (x[0] is e and x[1] == k))
                    messages.append("thought %d has the same text as thought %d of %s"
                                    % (k, ok, o.ident()))
        for text in messages:
            result.problems.append((e.ident(), text))
        if well_formed:
            sessions_of[e.path].append(s)
        else:
            result.skipped += 1
    result.files = [(p, sessions_of[p]) for p, _ in result.files]
    return result


# ----------------------------------------------------------------------------------------------
# Replay planning (README Section 3), as far as it can be known without running a model


def plan_runs(thoughts, count=REPLAY_COUNT, settle=REPLAY_SETTLE, quiet=REPLAY_QUIET):
    """The runs the app's triggers would start when every run files and writes every thought.

    `thoughts` is a list of (n, at) pairs, `at` in seconds. After a thought at time a, with `next`
    the time of the following thought: when at least `count` thoughts are waiting and `next` is
    later than a + settle, a run starts at a + settle; otherwise, when `next` is later than
    a + quiet (or there is none), a run starts at a + quiet. A thought that arrives exactly at the
    start time does not let the run fire (the same rule as test/native/support/corpus_replay.dart).
    Returns the thought numbers of each run.
    """
    ordered = sorted(thoughts, key=lambda p: (p[1], p[0]))
    runs, fresh = [], []
    for i, (n, at) in enumerate(ordered):
        fresh.append(n)
        last = i + 1 >= len(ordered)
        nxt = None if last else ordered[i + 1][1]
        if len(fresh) >= count and (last or nxt > at + settle):
            runs.append(fresh)
            fresh = []
        elif last or nxt > at + quiet:
            runs.append(fresh)
            fresh = []
    return runs


def format_runs(session_id, runs):
    body = " ".join("[" + ",".join(str(n) for n in r) + "]" for r in runs)
    return "%s: %d run%s %s" % (session_id, len(runs), "" if len(runs) == 1 else "s", body)


# ----------------------------------------------------------------------------------------------
# Tables


def render_table(header, rows):
    grid = [[str(c) for c in header]] + [[str(c) for c in r] for r in rows]
    widths = [max(len(r[i]) for r in grid) for i in range(len(header))]
    lines = []
    for k, r in enumerate(grid):
        lines.append("  ".join(c.ljust(w) if i == 0 else c.rjust(w)
                               for i, (c, w) in enumerate(zip(r, widths))).rstrip())
        if k == 0:
            lines.append("  ".join("-" * w for w in widths))
    return "\n".join(lines)


def shares_folder(s):
    """True when two different letters have the same first accepted folder."""
    letters = defaultdict(set)
    for t in s["thoughts"]:
        letters[t["folder"][0]].add(letter(t["note"]))
    return any(len(v) > 1 for v in letters.values())


def profile(sessions):
    """The cells of the corpus table for a list of well-formed sessions."""
    thoughts = [t for s in sessions for t in s["thoughts"]]
    counts = [words(t["text"]) for t in thoughts]
    voice = [t for t in thoughts if t["kind"] == "voice"]
    habitual = [t for t in voice
                if (norm(t["text"]) + " ").startswith(("i need to ", "remind me "))]
    facts = [len(s["facts"]) for s in sessions]
    return [
        len(sessions),
        len(thoughts),
        sum(counts),
        ("%g" % statistics.median(counts)) if counts else "-",
        max(counts) if counts else "-",
        ("%.0f%%" % (100.0 * len(habitual) / len(voice))) if voice else "-",
        sum(1 for s in sessions if shares_folder(s)),
        sum(1 for t in thoughts if len(t["note"]) > 1),
        sum(1 for t in thoughts if t.get("also")),
        ("%.1f" % (sum(facts) / len(facts))) if facts else "-",
    ]


PROFILE_HEADER = ["file", "sessions", "thoughts", "words", "median", "longest",
                  "I need to/Remind me", "same-folder sessions", "either-way", "also",
                  "facts/session"]


def profile_table(result):
    rows = [[os.path.basename(path)] + profile(sessions) for path, sessions in result.files]
    every = [s for _, sessions in result.files for s in sessions]
    rows.append(["TOTAL"] + profile(every))
    return render_table(PROFILE_HEADER, rows)


# ----------------------------------------------------------------------------------------------


def main(argv=None):
    ap = argparse.ArgumentParser(description="Checks the synthesis lab corpus against SPEC.md.")
    ap.add_argument("--corpus", default=DEFAULT_CORPUS, help="corpus folder (default: next to this script)")
    ap.add_argument("--runs", action="store_true", help="list the runs replay mode would make")
    ap.add_argument("files", nargs="*", help="session files to check (default: all of sessions/)")
    args = ap.parse_args(argv)
    if not os.path.isfile(os.path.join(args.corpus, "speakers.json")):
        print("error: %s has no speakers.json" % args.corpus, file=sys.stderr)
        return 2
    result = lint_corpus(args.corpus, args.files or None)
    for who, text in result.problems:
        print("PROBLEM %s: %s" % (who, text))
    print()
    print(profile_table(result))
    if result.skipped:
        print("\n%d session(s) with problems in their fields are left out of the table."
              % result.skipped)
    if args.runs:
        print()
        for _, sessions in result.files:
            for s in sessions:
                runs = plan_runs([(t["n"], int(t["at"])) for t in s["thoughts"]])
                print(format_runs(s["id"], runs))
    print("\n%s" % ("%d problem(s)." % len(result.problems) if result.problems else "No problems."))
    return 1 if result.problems else 0


if __name__ == "__main__":
    sys.exit(main())
