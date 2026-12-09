"""Builds a review page. Usage: python3 build.py <run out dir> [--list] [--audio DIR] [--out FILE]
                              [--round 2 --today DIR [--wav DIR]]

Round 1 (the default, finished: its output must not change): the first review page, template.html.
Part A: fifteen tuning sessions of the baseline run, chosen by a fixed rule. Part B: partb.py.
Part C: partc.py (optional). Writes note-review.html beside this file unless --out names another file.
Part A shows, under each thought the computer voice spoke (corpus field "said"), what was spoken and, when
DIR holds <session>_<n>.mp4 (default: audio/ beside this file), a player for it at audio/<session>_<n>.mp4.

Round 2 (--round 2): the second page, template2.html, for the new notes. <run out dir> is the run that wrote
them (out/app3_tune); --today DIR is the run of what the app writes today (out/base_4b_replay), shown folded under
each session. Forty sessions: the fifteen of round 1, then twenty-five by the rule above choose_round2().
--wav DIR (optional) holds <session>_<n>.wav of the computer-voice thoughts; any clip missing from --audio DIR
is converted there with afconvert (macOS; the file is named .mp4 because the page host serves .mp4, not .m4a).
Writes note-review-2.html beside this file unless --out names another file; --list prints the forty and stops.
"""
import glob
import hashlib
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CORPUS = os.path.join(HERE, "..", "corpus")
sys.path.insert(0, HERE)
from partb import PART_B  # noqa: E402

try:
    from partc import PART_C  # noqa: E402
except ImportError:
    PART_C = []

ROLE = {
    "maya": "A product designer", "arjun": "An engineering student", "denise": "A primary school teacher and mother",
    "kofi": "A caterer who runs his own business", "elena": "A freelance translator", "walter": "A retired engineer",
    "priya": "An intensive-care nurse", "sam": "A startup founder", "hana": "A PhD student",
    "marcus": "A self-employed builder", "leila": "A marketing manager with a baby", "tomas": "A game developer and streamer",
    "grace": "A family lawyer", "nikhil": "An engineering manager", "sofia": "An architect", "omar": "An agency owner",
}
DEFAULT = ["Work", "Personal", "Journal", "Uncategorized"]
PART_A_COUNTS = [("everyday", 4), ("messy_speech", 2), ("broken_language", 2), ("grouping", 2), ("typed", 1),
                 ("facts", 1), ("feelings", 1), ("traps", 1), ("additions", 1)]


def option(name, default):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default


run_dir = sys.argv[1]
ROUND = option("--round", "1")
TODAY_DIR = option("--today", None)
AUDIO_DIR = option("--audio", os.path.join(HERE, "audio"))
OUT = option("--out", os.path.join(HERE, "note-review-2.html" if ROUND == "2" else "note-review.html"))
held = set(json.load(open(CORPUS + "/split.json"))["held"])
speakers = json.load(open(CORPUS + "/speakers.json"))
sessions = {}
for path in sorted(glob.glob(CORPUS + "/sessions/*.json")):
    for s in json.load(open(path)):
        sessions[s["id"]] = s


def folders_of(speaker):
    f = speakers[speaker]["folders"]
    return DEFAULT if f == "default" else [x["name"] for x in f]


def who(speaker):
    names = folders_of(speaker)
    shown = ", ".join(names) if len(names) <= 9 else ", ".join(names[:8]) + " and %d more" % (len(names) - 8)
    return "Folders: " + shown


def plain(text):
    """Lower-case letters and digits only, so case, punctuation and spacing do not count as a difference."""
    return re.sub(r"[\W_]+", "", text.casefold())


def spoken_by_computer(session, t):
    """Extra fields for a thought that a computer voice spoke: what it was given and its audio file."""
    if "said" not in t:
        return {}
    extra = {"computer": True}
    if plain(t["said"]) != plain(t["text"]):
        extra["said"] = t["said"]
    name = "%s_%d.mp4" % (session["id"], t["n"])
    if os.path.exists(os.path.join(AUDIO_DIR, name)):
        extra["audio"] = "audio/" + name
    return extra


def thoughts_of(session, only=None, speech=False):
    return [dict({"n": t["n"], "kind": t["kind"], "text": t["text"], "at": t["at"]},
                 **(spoken_by_computer(session, t) if speech else {}))
            for t in session["thoughts"] if only is None or t["n"] in only]


def run_notes(sid, directory=None):
    r = json.load(open(os.path.join(directory or run_dir, sid + ".json")))
    return [{"folder": n["folder"], "text": n["text"]} for n in r["notes"]]


used_in_b = {b["session"] for b in PART_B}
part_a = []
taken_speakers = []
for group, want in PART_A_COUNTS:
    pool = []
    for sid, s in sessions.items():
        if s["group"] != group or sid in held or sid in used_in_b:
            continue
        words = sum(len(t["text"].split()) for t in s["thoughts"])
        low = 6 if group == "additions" else 2
        high = 9 if group == "additions" else 7
        if not low <= len(s["thoughts"]) <= high or words > (300 if group == "additions" else 230):
            continue
        pool.append(sid)
    pool.sort(key=lambda i: hashlib.sha1(("r1:" + i).encode()).hexdigest())
    got = 0
    for prefer_new_speaker in (True, False):
        for sid in pool:
            if got >= want:
                break
            sp = sessions[sid]["speaker"]
            if any(a["id"] == sid for a in part_a) or (prefer_new_speaker and sp in taken_speakers):
                continue
            s = sessions[sid]
            part_a.append({"id": sid, "title": ROLE[sp], "who": who(sp), "thoughts": thoughts_of(s, speech=True), "notes": run_notes(sid)})
            taken_speakers.append(sp)
            got += 1

# ---------------------------------------------------------------------------------------------------------------
# Round 2. Forty sessions of the tuning set, which is every session the run directory holds (never one listed as
# held in corpus/split.json, never an id starting "str-"). The fifteen of round 1 come first, in round 1's order,
# found by the Part A rule above. The twenty-five more come from choose_round2(), whose rule is fixed so that
# the page can be rebuilt with the same sessions:
#   1. Pool: a session of the run that is not in round 1, has at least one note in the run and in --today, and is
#      short enough to read (the Part A bounds; a "long" session may have up to 500 words).
#   2. The pool is put in order by sha1("r2:" + id), the same hash choice as round 1 with its own salt.
#   3. ROUND2_EXTRA says how many more sessions each group gets; the groups are spread over the corpus.
#   4. Journal: until JOURNAL_MIN sessions of the forty hold a note whose folder's last path segment is Journal
#      (new notes, the ones on the page), the first pool sessions in hash order that hold one and whose group still
#      has room are taken. They count against their group's number.
#   5. The rest of each group's number is filled from the pool in hash order.
#   6. No speaker gets more than MAX_PER_SPEAKER of the forty. The extra twenty-five are shown in group order
#      (the order of ROUND2_EXTRA), then hash order.
ROUND2_EXTRA = [("everyday", 6), ("messy_speech", 3), ("broken_language", 3), ("grouping", 3), ("facts", 2),
                ("typed", 2), ("feelings", 2), ("traps", 1), ("long", 1), ("additions", 2)]
JOURNAL_MIN = 6
MAX_PER_SPEAKER = 3
TUNE_TOTAL = 40


def is_journal(folder):
    return folder.split("/")[-1].strip() == "Journal"


def has_journal(notes):
    return any(is_journal(n["folder"]) for n in notes)


def fits_review(s):
    """Short enough to read in full: the Part A bounds, and up to 500 words for a "long" session."""
    words = sum(len(t["text"].split()) for t in s["thoughts"])
    count = len(s["thoughts"])
    if s["group"] == "long":
        return count <= 3 and words <= 500
    if s["group"] == "additions":
        return 6 <= count <= 9 and words <= 300
    return 2 <= count <= 7 and words <= 230


def run_ids(directory):
    return sorted(os.path.basename(p)[:-5] for p in glob.glob(os.path.join(directory, "*.json"))
                  if not os.path.basename(p).startswith("_"))


def choose_round2(first):
    """The forty session ids of round 2: the ids of round 1 (given), then the twenty-five chosen by the rule above."""
    if not TODAY_DIR:
        sys.exit("--round 2 needs --today DIR (the run of what the app writes today)")
    new_notes = {sid: run_notes(sid) for sid in run_ids(run_dir) if sid not in held and not sid.startswith("str-")}
    today_have = set(run_ids(TODAY_DIR))
    for sid in first:
        assert sid in new_notes and sid in today_have and new_notes[sid], "round 1 session missing from a run: " + sid
    chosen = list(first)
    room = dict(ROUND2_EXTRA)
    per_speaker = {}
    for sid in chosen:
        per_speaker[sessions[sid]["speaker"]] = per_speaker.get(sessions[sid]["speaker"], 0) + 1
    journal = sum(1 for sid in chosen if has_journal(new_notes[sid]))
    pool = sorted((sid for sid, notes in new_notes.items()
                   if sid not in chosen and sid in today_have and notes and fits_review(sessions[sid])),
                  key=lambda i: hashlib.sha1(("r2:" + i).encode()).hexdigest())

    def take(sid):
        s = sessions[sid]
        if sid in chosen or not room.get(s["group"]) or per_speaker.get(s["speaker"], 0) >= MAX_PER_SPEAKER:
            return False
        chosen.append(sid)
        room[s["group"]] -= 1
        per_speaker[s["speaker"]] = per_speaker.get(s["speaker"], 0) + 1
        return True

    for sid in pool:
        if journal >= JOURNAL_MIN:
            break
        if has_journal(new_notes[sid]) and take(sid):
            journal += 1
    for group, _ in ROUND2_EXTRA:
        for sid in pool:
            if room[group] == 0:
                break
            if sessions[sid]["group"] == group:
                take(sid)
    assert len(chosen) == TUNE_TOTAL and not any(room.values()) and journal >= JOURNAL_MIN, (len(chosen), room, journal)
    assert not any(sid in held or sid.startswith("str-") for sid in chosen)
    order = {g: i for i, (g, _) in enumerate(ROUND2_EXTRA)}
    extra = sorted(chosen[len(first):], key=lambda i: (order[sessions[i]["group"]], hashlib.sha1(("r2:" + i).encode()).hexdigest()))
    return list(first) + extra


def ensure_clips(sid):
    """With --wav DIR, converts each computer-voice thought's <session>_<n>.wav into AUDIO_DIR/<session>_<n>.mp4 when missing."""
    wav_dir = option("--wav", None)
    if not wav_dir:
        return
    os.makedirs(AUDIO_DIR, exist_ok=True)
    for t in sessions[sid]["thoughts"]:
        name = "%s_%d" % (sid, t["n"])
        wav, clip = os.path.join(wav_dir, name + ".wav"), os.path.join(AUDIO_DIR, name + ".mp4")
        if "said" in t and os.path.exists(wav) and not os.path.exists(clip):
            subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", wav, clip], check=True)


def build_round2(first):
    ids = choose_round2(first)
    if "--list" in sys.argv:
        for sid in ids:
            s = sessions[sid]
            notes = run_notes(sid)
            print(sid, s["group"], s["speaker"], len(s["thoughts"]), "thoughts", len(notes), "notes",
                  sum(1 for n in notes if is_journal(n["folder"])), "journal")
        return
    items = []
    for sid in ids:
        ensure_clips(sid)
        s = sessions[sid]
        items.append({"id": sid, "title": ROLE[s["speaker"]], "who": who(s["speaker"]),
                      "thoughts": thoughts_of(s, speech=True), "notes": run_notes(sid), "today": run_notes(sid, TODAY_DIR)})
    blob = json.dumps({"items": items}, ensure_ascii=False).replace("<", "\\u003c")
    html = open(os.path.join(HERE, "template2.html"), encoding="utf-8").read().replace("__DATA__", blob)
    open(OUT, "w", encoding="utf-8").write(html)
    voiced = [t for it in items for t in it["thoughts"] if t.get("computer")]
    clips = [t["audio"] for t in voiced if "audio" in t]
    size = sum(os.path.getsize(os.path.join(AUDIO_DIR, os.path.basename(c))) for c in clips)
    print("wrote", OUT, len(html), "bytes;", len(items), "sessions,", sum(len(it["notes"]) for it in items), "notes,",
          sum(1 for it in items for n in it["notes"] if is_journal(n["folder"])), "journal notes in",
          sum(1 for it in items if has_journal(it["notes"])), "sessions,", len(voiced), "computer-voice thoughts,",
          len(clips), "with audio,", size, "bytes of audio,", sum(len(it["today"]) for it in items), "notes of today")
    missing = [t for t in voiced if "audio" not in t]
    if missing:
        print("WARNING: computer-voice thoughts without a clip:", len(missing))


if ROUND == "2":
    build_round2([a["id"] for a in part_a])
    sys.exit(0)

part_b = []
for b in PART_B:
    s = sessions[b["session"]]
    assert b["session"] not in held, b["session"]
    options = []
    for o in b["options"]:
        notes = o.get("notes")
        if o["key"] == "today":
            notes = run_notes(b["session"])
        options.append({"key": o["key"], "label": o["label"], "blurb": o["blurb"], "notes": notes})
    part_b.append({"id": b["id"], "title": b["title"], "who": ROLE[s["speaker"]] + ". " + who(s["speaker"]),
                   "question": b["question"], "thoughts": thoughts_of(s, b.get("only_thoughts")), "options": options})

if "--list" in sys.argv:
    for a in part_a:
        s = sessions[a["id"]]
        print(a["id"], s["group"], s["speaker"], len(a["thoughts"]), "thoughts", len(a["notes"]), "notes")
    words = sum(len(t["text"].split()) for a in part_a for t in a["thoughts"]) + sum(len(n["text"].split()) for a in part_a for n in a["notes"])
    print("Part A words to read:", words)
    sys.exit(0)

data = {"partA": part_a, "partB": part_b, "partC": PART_C}
blob = json.dumps(data, ensure_ascii=False).replace("<", "\\u003c")
html = open(os.path.join(HERE, "template.html"), encoding="utf-8").read().replace("__DATA__", blob)
open(OUT, "w", encoding="utf-8").write(html)
shown = [t for a in part_a for t in a["thoughts"] if t.get("computer")]
print("wrote", OUT, len(html), "bytes;", len(part_a), "A,", len(part_b), "B,", len(PART_C), "C;",
      len(shown), "computer-voice thoughts,", sum(1 for t in shown if "said" in t), "with a second line,",
      sum(1 for t in shown if "audio" in t), "with audio")
