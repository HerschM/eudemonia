#!/usr/bin/env python3
"""Self-test of the synthesis lab scripts: python3 tool/synthesis_lab/selftest.py

Builds a tiny corpus and a tiny run in a temporary folder, checks the numbers of check.py and the
rules of lint.py and make_split.py against values worked out by hand, and prints `selftest OK`.
"""
import contextlib
import copy
import hashlib
import io
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import check  # noqa: E402
import lint  # noqa: E402
import make_split  # noqa: E402

SPEAKERS = {
    "maya": {"who": "Designer in London.", "speech": "Quick.", "accent": "en_GB",
             "folders": "default"},
    "nik": {"who": "Manager in Bengaluru.", "speech": "Fluent.", "accent": "en_IN", "folders": [
        {"name": "Work", "description": "the job"},
        {"name": "Work / Atlas app", "description": "the app"},
        {"name": "Work / Hiring", "description": "candidates"},
        {"name": "Personal", "description": "life"},
        {"name": "Journal", "description": "feelings"},
        {"name": "Uncategorized", "description": "nothing fits"},
    ]},
}


def thought(n, at, text, folder, note, kind="voice", also=None):
    t = {"n": n, "at": at, "kind": kind, "text": text, "folder": folder, "note": note}
    if also:
        t["also"] = also
    return t


def session(sid, group, speaker, thoughts, facts, never=None):
    return {"id": sid, "group": group, "speaker": speaker, "start": "2026-10-13T18:05:00",
            "about": "Selftest session.", "watch": "Selftest session.", "thoughts": thoughts,
            "facts": facts, "never": never or []}


def write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)


def make_corpus(root, files):
    """A corpus folder with speakers.json and the given {file name: JSON data} in sessions/."""
    corpus = os.path.join(root, "corpus")
    write_json(os.path.join(corpus, "speakers.json"), SPEAKERS)
    for name, data in files.items():
        write_json(os.path.join(corpus, "sessions", name), data)
    return corpus


def approx(a, b, eps=1e-9):
    return abs(a - b) < eps


def quietly(fn, *args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
        code = fn(*args)
    return code, out.getvalue()


# ----------------------------------------------------------------------------------------------
# The tiny corpus and its run

SEL1 = session("sel-001", "everyday", "maya", [
    thought(1, 0, "Dentist is on Monday, no wait, Tuesday, at nine thirty, and I should not forget "
                  "the insurance card.", ["Personal"], "A"),
    thought(2, 60, "Oh and buy oat milk on the way back from the dentist, the big carton.",
            ["Personal"], "A"),
    thought(3, 120, "Anna says Tom's birthday dinner could be at the Italian place, I still have no "
                    "idea about a present.", ["Personal"], "B"),
    thought(4, 180, "The washing machine is making that noise again, I should look up a repair man.",
            ["Personal"], "C1"),
    thought(5, 240, "Need to renew the bus pass this week, also the library book is due.",
            ["Personal"], "C2"),
    thought(6, 300, "On the way home I remembered the dentist form and the insurance card again, "
                    "that is the other thing.", ["Personal"], "E", also=["A"]),
    thought(7, 360, "Quick thought about the garden, the tomatoes need staking before the weekend.",
            ["Personal"], "F"),
], [
    {"n": 1, "any": ["nine thirty", "9:30"]},
    {"n": 2, "any": ["oat milk"]},
    {"n": 3, "any": ["Anna"]},
    {"n": 7, "any": ["tomatoes"]},
], never=["Monday"])

SEL2 = session("sel-002", "traps", "nik", [
    thought(1, 0, "The Atlas release candidate crashes on the login screen for older phones, need a "
                  "ticket for it.", ["Work / Atlas app"], "A"),
    thought(2, 90, "Second candidate for the backend role was good, send the offer on Friday.",
            ["Work / Hiring", "Work"], "B"),
], [{"n": 1, "any": ["login screen"]}, {"n": 2, "any": ["Friday"]}])

SEL3 = session("sel-003", "everyday", "maya", [
    thought(1, 0, "Call the plumber about the leaking tap tomorrow morning.", ["Personal"], "A"),
], [{"n": 1, "any": ["plumber"]}])


def turn(kind, prompt, reused, output, ms=1000):
    return {"kind": kind, "promptTokens": prompt, "reusedPromptTokens": reused,
            "outputTokens": output, "ms": ms, "hitOutputCap": False, "text": "x"}


REASON = "the note leaves out thought(s) [7] because it is too short"

RUN1 = {
    "id": "sel-001", "mode": "replay", "profile": "qwen3_4b", "model": "m.gguf",
    "runs": [
        {"index": 1, "at": 300, "thoughts": [1, 2, 3, 4],
         "turns": [turn("organise", 500, 0, 20), turn("write", 700, 100, 100)],
         "rejections": [], "unfiled": [], "unwritten": []},
        {"index": 2, "at": 1200, "thoughts": [5, 6, 7],
         "turns": [turn("organise", 600, 0, 10), turn("write", 800, 200, 120)],
         "rejections": [{"kind": "write", "thoughts": [7], "reason": REASON}],
         "unfiled": [], "unwritten": [7]},
        {"index": 3, "at": 2100, "thoughts": [7], "turns": [turn("write", 300, 0, 40)],
         "rejections": [{"kind": "write", "thoughts": [7], "reason": REASON}],
         "unfiled": [], "unwritten": [7]},
    ],
    "notes": [
        {"key": "S1", "folder": "Personal", "style": "organised", "thoughts": [1, 3],
         "text": "**Dentist and Tom's birthday**\n"
                 "- Dentist is on Monday, no, Tuesday at nine thirty.\n"
                 "- Birthday dinner at the Italian place, still no present idea."},
        {"key": "S2", "folder": "Journal", "style": "organised", "thoughts": [2, 6],
         "text": "**Dentist errands**\n- Book the next check up.\n- Insurance card and dentist form."},
        {"key": "S3", "folder": "Personal", "style": "organised", "thoughts": [4, 5],
         "text": "**Home, errands and other tasks**\n"
                 "- Washing machine noise, find a repair man.\n"
                 "- Oat milk, big carton.\n"
                 "- Renew the bus pass. Library book is due.\n"
                 "- Check the transcript for the dentist."},
    ],
    "unfiled": [], "unwritten": [7], "seconds": 12.5,
}

RUN2 = {
    "id": "sel-002", "mode": "replay", "profile": "qwen3_4b", "model": "m.gguf",
    "runs": [{"index": 1, "at": 900, "thoughts": [1, 2],
              "turns": [turn("organise", 400, 0, 10), turn("write", 500, 0, 50)],
              "rejections": [], "unfiled": [], "unwritten": []}],
    "notes": [
        {"key": "S1", "folder": "Work / Hiring", "style": "organised", "thoughts": [1],
         "text": "**Atlas crash**\n- The login screen crashes on older phones."},
        {"key": "S2", "folder": "Work / Hiring", "style": "organised", "thoughts": [2],
         "text": "**Offer**\n- Send the offer on Friday."},
    ],
    "unfiled": [], "unwritten": [], "seconds": 4.0,
}

# A second run of the same sessions: everything of sel-001 on one note, sel-002 thought 2 unfiled.
RUN1_B = dict(copy.deepcopy(RUN1), notes=[
    {"key": "S1", "folder": "Personal", "style": "organised", "thoughts": [1, 2, 3, 4, 5, 6, 7],
     "text": "**Dentist and more**\n- Nine thirty at the dentist.\n- Oat milk.\n- Anna and Tom.\n"
             "- Tomatoes need staking."}], unwritten=[])
RUN2_B = dict(copy.deepcopy(RUN2), notes=[RUN2["notes"][0]], unfiled=[2])

# A session of one thought has no pair at all: no per-session rate counts it.
RUN3 = {
    "id": "sel-003", "mode": "replay", "profile": "qwen3_4b", "model": "m.gguf", "runs": [],
    "notes": [{"key": "S1", "folder": "Personal", "style": "organised", "thoughts": [1],
               "text": "**Plumber**\n- Call the plumber tomorrow morning."}],
    "unfiled": [], "unwritten": [], "seconds": 1.0,
}


# ----------------------------------------------------------------------------------------------
# Checks


def test_pair_relations():
    def th(note, also=None):
        return {"note": note, "also": also or []}
    rel = check.pair_relation
    assert rel(th("A"), th("A")) == "together"
    assert rel(th("A1"), th("A1")) == "together"
    assert rel(th("A1"), th("A2")) == "either"
    assert rel(th("A"), th("A2")) == "either"
    assert rel(th("A"), th("B")) == "apart"
    assert rel(th("A1"), th("B")) == "apart"
    assert rel(th("A", ["B"]), th("B")) == "either"
    assert rel(th("B"), th("A", ["B"])) == "either"
    assert rel(th("A", ["B"]), th("B3")) == "either"
    assert rel(th("A", ["B"]), th("C")) == "apart"


def test_fact_matching():
    from labtext import has_fact
    assert has_fact("I took Dijon tablets but no use.", "Dijon tablet")
    assert has_fact("Two boxes arrived.", "box")
    assert has_fact("The PTM is on the 14th.", "the 14th")
    assert not has_fact("I took a tablet from Dijon.", "Dijon tablet")
    assert not has_fact("The tablespoon is missing.", "table")


def test_note_form():
    f = check.note_form("**Weekend plans**\nA line that is no bullet.\n**Shopping**\n- Milk\n"
                        "**Calls**\n- Call Anna. Book the room.\n- I need to ring Bo\n"
                        "- I think it is Friday\n- um basically yes\n* [ ] Pay the bill\n"
                        "• [x] Done")
    assert f["title"] == "Weekend plans" and f["title_words"] == 2 and not f["catch_all"]
    assert f["headings"] == 2, f
    assert f["single_headings"] == 1, f  # Shopping has one bullet, Calls has six
    assert f["bullets"] == 7, f  # task lines and the round bullet count
    assert f["multi_bullets"] == 1, f  # only "Call Anna. Book the room."
    assert f["need_bullets"] == 1 and f["think_bullets"] == 1
    assert f["filler_hits"] == 2, f  # um, basically
    h = check.note_form("# Title with hash\n## Sub\n- a")
    assert h["title"] == "Title with hash" and h["headings"] == 1 and h["single_headings"] == 1
    plain = check.note_form("Just a plain line\n- a bullet\n**A heading**\n- b")
    assert plain["title"] is None and plain["headings"] == 1 and plain["bullets"] == 2
    assert check.note_form("")["title"] is None
    lead = check.note_form("\n  \n**Title after blank lines**\n- a")
    assert lead["title"] == "Title after blank lines" and lead["headings"] == 0, lead
    # A bold span among other words is no heading.
    assert check.note_form("**Bold** and more\n- x")["title"] is None
    assert check.is_catch_all("Shopping, errands and other tasks")
    assert check.is_catch_all("Various things")
    assert check.is_catch_all("Meeting notes")
    assert check.is_catch_all("Milk, eggs, bread")
    assert check.is_catch_all("Fish & chips & beer")
    assert not check.is_catch_all("Dentist and gym")
    assert not check.is_catch_all("Dentist on Tuesday")
    assert check.sentence_ends("Call Anna. Book the room.") == 2
    assert check.sentence_ends("Call Anna and book the room.") == 1
    assert check.sentence_ends("Dr. smith is in. Fine") == 1


def test_copied():
    thought_texts = ["So the dentist is on Tuesday at nine thirty and then I need to buy oat milk"]
    done, grams = check.copied_share(
        "Dentist is on Tuesday at nine thirty, and then I need to buy oat milk.",
        thought_texts)
    assert grams > 0 and done == grams, (done, grams)
    done, grams = check.copied_share("Tuesday 9:30 dentist. Oat milk to buy.", thought_texts)
    assert grams > 0 and done == 0, (done, grams)
    assert check.copied_share("too short", thought_texts) == (0, 0)


def test_phone_time():
    turns = [turn("write", 1000, 200, 29)]
    off = check.phone_seconds(turns, check.READ_OFF_SCREEN, check.WRITE_OFF_SCREEN)
    on = check.phone_seconds(turns, check.READ_ON_SCREEN, check.WRITE_ON_SCREEN)
    assert approx(off, 800 / 9.75 + 29 / 2.9), off
    assert approx(on, 800 / 16.5 + 29 / 3.1), on
    assert (check.READ_OFF_SCREEN, check.WRITE_OFF_SCREEN) == (9.75, 2.9)
    assert (check.READ_ON_SCREEN, check.WRITE_ON_SCREEN) == (16.5, 3.1)
    assert approx(check.percentile([1, 2, 3, 4, 5], 90), 4.6)
    assert check.percentile([7], 90) == 7
    s = check.spread([1, 2, 3, 4, 5])
    assert s["mean"] == 3 and s["median"] == 3 and approx(s["p90"], 4.6)
    assert check.spread([]) is None


def test_scoring_of_one_session():
    t, d = check.score_session(SEL1, RUN1)
    assert (t["thoughts"], t["written"], t["unfiled"], t["unwritten"]) == (7, 6, 0, 1), t
    assert d["unwritten"] == [7] and d["unfiled"] == []
    # Folder accuracy: thoughts 2 and 6 sit in a Journal note, the others are right.
    assert t["folder_ok"] == 4 and t["folder_top_ok"] == 4
    # Pairs of the six written thoughts (A A B C1 C2 E+A): see the worked table in the brief.
    assert (t["pt"], t["pt_kept"]) == (1, 0), t  # 1-2 are one label on two notes
    assert (t["pa"], t["pa_kept"]) == (11, 10), t  # only 1-3 share a note
    assert t["pe"] == 3, t  # 1-6 and 2-6 through `also`, 4-5 through C1/C2
    assert t["mixed"] == 1 and t["notes"] == 3  # S1 holds A and B; S2 holds a thought with `also`
    assert d["mixed"][0]["note"] == "S1"
    assert (t["labels_multi"], t["labels_split"]) == (1, 1)  # label A lies on S1 and S2
    m = check.derive(t)
    assert m["kept_together"] == 0.0 and approx(m["kept_apart"], 10 / 11)
    assert approx(m["pair_agreement"], 10 / 12) and approx(m["mixed_share"], 1 / 3)
    # One session: its own rates are the per-session means.
    assert m["kept_together_per_session"] == 0.0 and m["kept_together_sessions"] == 1
    assert approx(m["kept_apart_per_session"], 10 / 11) and m["kept_apart_sessions"] == 1
    assert approx(m["pair_agreement_per_session"], 10 / 12) and m["pair_agreement_sessions"] == 1
    # Facts: kept, kept elsewhere, lost, lost because the thought is unwritten.
    status = {f["n"]: f["status"] for f in d["facts"]}
    assert status == {1: "kept", 2: "kept_elsewhere", 3: "lost", 7: "lost_unwritten"}, status
    assert (t["f_kept"], t["f_else"], t["f_lost"], t["f_unwritten"], t["facts"]) == (1, 1, 1, 1, 4)
    # Forbidden and warning phrases.
    assert [(h["type"], h["phrase"], h["note"]) for h in d["hits"]] == [
        ("never", "Monday", "S1"), ("warning", "transcript", "S3")], d["hits"]
    assert (t["never_hits"], t["warn_hits"]) == (1, 1)
    # Form of the three notes.
    assert (m["titled"], m["untitled"], m["catch_all"], m["title_over6"]) == (3, 0, 1, 0), m
    assert (m["bullets"], m["multi_bullets"], m["headings"]) == (8, 1, 0), m
    assert m["numw_notes"] == 1 and m["numw_thoughts"] == 1
    assert (m["filler_hits"], m["need_bullets"], m["think_bullets"]) == (0, 0, 0), m
    # Cost: three runs, thought 7 tried twice; the thought costs add up to the session cost.
    assert (t["runs"], t["turns"]) == (3, 5)
    assert (t["prompt"], t["reused"], t["output"]) == (2900, 300, 290)
    assert t["rejected"] == 2 and t["rej_kind"] == {"write": 2}
    assert dict(t["reasons"]) == {("write", REASON[:40]): 2}, t["reasons"]
    assert approx(t["mac"], 12.5)
    assert len(t["thought_off"]) == 7 and len(t["thought_on"]) == 7
    assert approx(sum(t["thought_off"]), t["sess_off"][0])
    assert approx(sum(t["thought_on"]), t["sess_on"][0])
    run_off = [check.phone_seconds(r["turns"], check.READ_OFF_SCREEN, check.WRITE_OFF_SCREEN)
               for r in RUN1["runs"]]
    assert all(approx(a, b) for a, b in zip(t["run_off"], run_off))
    assert approx(t["sess_off"][0], sum(run_off))
    # Thoughts 1-4 share run 1, thought 7 pays for runs 2 and 3.
    assert approx(t["thought_off"][0], run_off[0] / 4)
    assert approx(t["thought_off"][-1], run_off[1] / 3 + run_off[2])
    # A thought the run reports as unfiled is unfiled, not unwritten.
    b = dict(copy.deepcopy(RUN1), unfiled=[7], unwritten=[])
    t2, d2 = check.score_session(SEL1, b)
    assert (t2["unfiled"], t2["unwritten"], d2["unfiled"]) == (1, 0, [7])
    # Two-level folders: the top level can be right when the folder is not.
    t3, _ = check.score_session(SEL2, RUN2)
    assert (t3["written"], t3["folder_ok"], t3["folder_top_ok"]) == (2, 1, 2), t3
    # Everything on one note: a mixed note, no lost fact.
    t4, d4 = check.score_session(SEL1, RUN1_B)
    m4 = check.derive(t4)
    assert m4["mixed"] == 1 and m4["f_lost"] == 0 and m4["f_unwritten"] == 0, m4
    assert m4["f_kept"] == 4, m4


def test_per_session_means():
    t1, _ = check.score_session(SEL1, RUN1)   # 1 together pair (0 kept), 11 apart pairs (10 kept)
    t2, _ = check.score_session(SEL2, RUN2)   # no together pair, 1 apart pair (1 kept)
    t3, _ = check.score_session(SEL3, RUN3)   # no pair at all
    assert (t3.get("pt", 0), t3.get("pa", 0)) == (0, 0), t3
    m3 = check.derive(t3)
    assert m3["kept_together_per_session"] is None and m3["kept_together_sessions"] == 0
    assert m3["kept_apart_per_session"] is None and m3["pair_agreement_per_session"] is None
    assert m3["pair_agreement_sessions"] == 0
    m2 = check.derive(t2)
    assert m2["kept_together_per_session"] is None and m2["kept_together_sessions"] == 0
    assert m2["kept_apart_per_session"] == 1.0 and m2["pair_agreement_per_session"] == 1.0
    # All three together: the means are over the sessions that have the pair, the pooled rates over pairs.
    m = check.derive(check.total([t1, t2, t3]))
    assert m["sessions"] == 3
    assert m["kept_together_per_session"] == 0.0 and m["kept_together_sessions"] == 1
    assert approx(m["kept_apart_per_session"], (10 / 11 + 1) / 2) and m["kept_apart_sessions"] == 2
    assert approx(m["pair_agreement_per_session"], (10 / 12 + 1) / 2) and m["pair_agreement_sessions"] == 2
    assert approx(m["kept_apart"], 11 / 12) and approx(m["pair_agreement"], 11 / 13)  # pooled, unchanged
    assert not approx(m["pair_agreement_per_session"], m["pair_agreement"], 1e-3)
    rows = {label: (text, value, unit) for label, text, value, unit in check.headline_rows(m)}
    for label, value in (("Kept together, per session", 0.0), ("Kept apart, per session", (10 / 11 + 1) / 2),
                         ("Pair agreement, per session", (10 / 12 + 1) / 2)):
        assert label in rows, label
        assert approx(rows[label][1], value) and rows[label][2] == "pct", rows[label]
    assert rows["Kept together, per session"][0] == "0.0% (1 session)", rows
    assert rows["Kept apart, per session"][0].endswith("(2 sessions)"), rows
    labels = [label for label, _, _, _ in check.headline_rows(m)]
    assert labels.index("Pair agreement") + 1 == labels.index("Kept together, per session")
    # A tally with no such session shows a dash.
    assert dict((l, t) for l, t, _, _ in check.headline_rows(m3))["Kept apart, per session"] == "-"


def test_plan_runs():
    plan = lint.plan_runs
    assert plan([(1, 0), (2, 5), (3, 10)]) == [[1, 2, 3]]  # three quick thoughts
    assert plan([(1, 0), (2, 5)]) == [[1, 2]]  # two thoughts: the 15 minute trigger
    assert plan([(1, 0), (2, 5), (3, 10), (4, 40)]) == [[1, 2, 3], [4]]  # one 30 s later
    assert plan([(1, 0), (2, 5), (3, 10), (4, 30)]) == [[1, 2, 3, 4]]  # exactly 20 s: no run yet
    assert plan([(1, 0), (2, 1000)]) == [[1], [2]]  # more than 15 minutes apart
    assert plan([(1, 0), (2, 900)]) == [[1, 2]]  # exactly 15 minutes: the thought arrives first
    assert plan([(1, 0), (2, 100), (3, 200)]) == [[1, 2, 3]]
    assert plan([]) == []
    ats = [0, 10, 20, 3020, 3040, 3060, 3080, 8000]
    runs = plan([(i + 1, a) for i, a in enumerate(ats)])
    assert runs == [[1, 2, 3], [4, 5, 6, 7], [8]], runs
    assert lint.format_runs("add-004", runs) == "add-004: 3 runs [1,2,3] [4,5,6,7] [8]"
    assert lint.format_runs("x-001", [[1]]) == "x-001: 1 run [1]"


def test_split():
    sizes = {"alpha": 10, "beta": 3, "gamma": 2, "delta": 1, "eps": 15}
    groups = {g: ["%s-%03d" % (g[:3], i) for i in range(n)] for g, n in sizes.items()}
    split = make_split.compute_split(groups)
    assert split["seed"] == 140
    assert split["held"] == sorted(split["held"])
    for g, n in sizes.items():
        count = sum(1 for i in groups[g] if i in split["held"])
        want = round(0.3 * n)
        if n >= 3:
            want = max(want, 1)
        assert count == want, (g, count, want)
    assert sum(1 for i in groups["delta"] if i in split["held"]) == 0  # one session: nothing held
    assert sum(1 for i in groups["beta"] if i in split["held"]) == 1  # three sessions: at least one
    # The held ones are the first by the hash of "140:<id>".
    ordered = sorted(groups["alpha"], key=lambda i: hashlib.sha1(("140:" + i).encode()).hexdigest())
    assert set(ordered[:3]) == {i for i in groups["alpha"] if i in split["held"]}
    assert make_split.compute_split(groups) == split
    with tempfile.TemporaryDirectory() as tmp:
        files = {"%s.json" % g: [session(i, g, "maya", [], []) for i in ids]
                 for g, ids in groups.items()}
        corpus = make_corpus(tmp, files)
        target = os.path.join(corpus, "split.json")
        code, out = quietly(make_split.main, ["--corpus", corpus])
        assert code == 0 and "alpha" in out, out
        with open(target, encoding="utf-8") as f:
            first = f.read()
        assert json.loads(first) == split
        code, _ = quietly(make_split.main, ["--corpus", corpus])
        assert code == 1  # refuses to overwrite
        with open(target, encoding="utf-8") as f:
            assert f.read() == first
        code, _ = quietly(make_split.main, ["--corpus", corpus, "--force"])
        assert code == 0
        with open(target, encoding="utf-8") as f:
            assert f.read() == first  # stable when run twice


# ----------------------------------------------------------------------------------------------
# lint.py

BASE = session("tst-001", "everyday", "maya", [
    thought(1, 0, "So the dentist moved my appointment to nine thirty on Thursday morning.",
            ["Personal"], "A"),
    thought(2, 30, "Also buy oat milk and bread on the way home tonight.", ["Personal"], "B1"),
    thought(3, 60, "tmrw call mum", ["Personal"], "B2", kind="typed"),
], [{"n": 1, "any": ["nine thirty", "9:30"]}, {"n": 2, "any": ["oat milk"]}])


def lint_texts(files):
    """The problem texts of a corpus holding {file name: data (JSON data or raw text)}."""
    with tempfile.TemporaryDirectory() as tmp:
        corpus = make_corpus(tmp, {})
        for name, data in files.items():
            path = os.path.join(corpus, "sessions", name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write(data if isinstance(data, str) else json.dumps(data))
        return [text for _, text in lint.lint_corpus(corpus).problems]


def broken(mutate):
    s = copy.deepcopy(BASE)
    mutate(s)
    return lint_texts({"t.json": [s]})


def expect(texts, needle):
    assert any(needle in t for t in texts), "no problem mentions %r in %r" % (needle, texts)


def expect_clean(texts):
    assert texts == [], texts


def test_lint():
    expect_clean(lint_texts({"t.json": [BASE]}))
    # Valid JSON, field types, required fields.
    expect(lint_texts({"t.json": "{oops"}), "invalid JSON")
    expect(lint_texts({"t.json": {"a": 1}}), "JSON array")
    expect(broken(lambda s: s["thoughts"][0].update(at="5")), "at must be a whole number")
    expect(broken(lambda s: s.update(about=5)), "about must be a string")
    expect(broken(lambda s: s.update(thoughts="none")), "thoughts must be a list")
    expect(broken(lambda s: s["thoughts"][0].update(folder="Personal")), "folder must be")
    expect(broken(lambda s: s.update(never="Monday")), "never must be a list")
    expect(broken(lambda s: s["facts"][0].update(any="nine thirty")), "any must be")
    for field in ("id", "group", "speaker", "start", "about", "watch", "thoughts", "facts"):
        expect(broken(lambda s, f=field: s.pop(f)), "required field %s is missing" % field)
    expect(broken(lambda s: s["thoughts"][0].pop("note")), "required field note is missing")
    # Ids.
    for bad in ("tst-1", "TST-001", "tst_001", "ts-001", "tsts-001", "tst-0001"):
        expect(broken(lambda s, b=bad: s.update(id=b)), "3 lowercase letters")
    other = copy.deepcopy(BASE)
    other["thoughts"] = [thought(1, 0, "A completely different thought about the garden gate.",
                                 ["Personal"], "A")]
    other["facts"] = [{"n": 1, "any": ["garden gate"]}]
    expect(lint_texts({"a.json": [BASE], "b.json": [other]}), "used twice")
    expect(lint_texts({"a.json": [BASE, other]}), "used twice")
    # Speaker and folders.
    expect(broken(lambda s: s.update(speaker="nobody")), "unknown speaker")
    expect(broken(lambda s: s["thoughts"][0].update(folder=["Nowhere"])), 'folder "Nowhere"')
    expect(broken(lambda s: s["thoughts"][0].update(folder=["Work / Atlas app"])),
           'folder "Work / Atlas app"')
    expect_clean(broken(lambda s: s["thoughts"][0].update(folder=["Uncategorized", "Work"])))
    expect_clean(broken(lambda s: s.update(speaker="nik")))  # Personal is in nik's list

    def nik_baby(s):
        s["speaker"] = "nik"
        s["thoughts"][0]["folder"] = ["Baby"]
    expect(broken(nik_baby), 'folder "Baby"')
    # n.
    expect(broken(lambda s: s["thoughts"][1].update(n=3)), "expected n=2")
    expect(broken(lambda s: s["thoughts"][0].update(n=0)), "expected n=1")
    # at: whole, rising, room for the words.
    expect(broken(lambda s: s["thoughts"][1].update(at=2.5)), "at must be a whole number")
    expect(broken(lambda s: s["thoughts"][1].update(at=0)), "does not come after")
    expect(broken(lambda s: s["thoughts"][2].update(at=10)), "does not come after")
    expect(broken(lambda s: s["thoughts"][1].update(at=2)), "needs")
    expect_clean(broken(lambda s: s["thoughts"][1].update(at=4)))

    def seven_words(s, gap):
        s["thoughts"][0]["text"] = "Dentist nine thirty one two three four"
        s["thoughts"][1]["at"] = gap
        s["thoughts"][2]["at"] = gap + 60
    expect_clean(broken(lambda s: seven_words(s, 2)))  # 7 words at 3.5 words a second: 2 s
    expect(broken(lambda s: seven_words(s, 1)), "needs")

    def typed_close(s, gap):
        s["thoughts"][1]["kind"] = "typed"
        s["thoughts"][2]["at"] = 30 + gap
    expect(broken(lambda s: typed_close(s, 1)), "typed thought 2")
    expect_clean(broken(lambda s: typed_close(s, 2)))
    # kind and labels.
    expect(broken(lambda s: s["thoughts"][0].update(kind="spoken")), "voice or typed")
    for bad in ("a", "AA", "A10", "1", "", "A "):
        expect(broken(lambda s, b=bad: s["thoughts"][0].update(note=b)), "label")
    expect(broken(lambda s: s["thoughts"][0].update(also=["b"])), "label")
    expect_clean(broken(lambda s: s["thoughts"][0].update(also=["B", "C3"])))
    # Labels in one sitting.

    def one_label(s, ats):
        for t, at in zip(s["thoughts"], ats):
            t["note"] = "A"
            t["at"] = at
    expect(broken(lambda s: one_label(s, [0, 60, 60 + 46 * 60])), "46 minutes")
    expect_clean(broken(lambda s: one_label(s, [0, 60, 60 + 45 * 60])))

    def four_in_two_hours(s):
        one_label(s, [0, 40 * 60, 80 * 60])
        s["thoughts"].append(thought(4, 120 * 60, "Fourth thing to check next week", ["Personal"], "A",
                                     kind="typed"))
    expect(broken(four_in_two_hours), "2 hours or more")
    # Facts.
    expect(broken(lambda s: s["facts"][0].update(n=9)), "does not exist")
    expect(broken(lambda s: s["facts"][1].update(any=["almond milk"])), "none of")
    expect(broken(lambda s: s["facts"][1].update(n=1)), "none of")
    expect_clean(broken(lambda s: s["facts"][0].update(any=["9:30", "NINE-THIRTY"])))
    expect(broken(lambda s: s.update(never=["oat milk"])), "never")  # the only spelling of a fact
    expect_clean(broken(lambda s: s.update(never=["nine thirty"])))  # 9:30 is another spelling
    expect_clean(broken(lambda s: s.update(never=["almond"])))
    # The same text twice in the corpus; short texts may repeat.
    twin = copy.deepcopy(BASE)
    twin["id"] = "tst-002"
    expect(lint_texts({"a.json": [BASE], "b.json": [twin]}), "same text")
    short_a = copy.deepcopy(BASE)
    short_b = copy.deepcopy(other)
    short_a["thoughts"][2]["text"] = "ok done"
    short_b["id"] = "tst-002"
    short_b["thoughts"].append(thought(2, 60, "ok done", ["Personal"], "A"))
    expect_clean(lint_texts({"a.json": [short_a], "b.json": [short_b]}))
    # The forbidden example scenes.
    scenes = {
        "Email Daniel the contract before Friday at nine thirty": True,
        "Flat on Park Street at nine thirty": True,
        "Ask Dev to move the release at nine thirty": True,
        "Buy stamps and post a letter at nine thirty": True,
        "The login button should be bigger at nine thirty": True,
        "Daniel called at nine thirty": False,
        "The developer release at nine thirty": False,
        "The login page at nine thirty": False,
        "Stamps at nine thirty": False,
    }
    for text, forbidden in scenes.items():
        texts = broken(lambda s, tx=text: s["thoughts"][0].update(text=tx))
        if forbidden:
            expect(texts, "forbidden example scene")
        else:
            expect_clean(texts)
    # Only the named files are reported; the rest of the corpus still counts for uniqueness.
    with tempfile.TemporaryDirectory() as tmp:
        corpus = make_corpus(tmp, {"a.json": [BASE], "b.json": [twin]})
        result = lint.lint_corpus(corpus, [os.path.join(corpus, "sessions", "b.json")])
        assert result.problems and all(who == "tst-002" for who, _ in result.problems), result.problems
        assert [os.path.basename(p) for p, _ in result.files] == ["b.json"]
        code, out = quietly(lint.main, ["--corpus", corpus, "--runs"])
        assert code == 1 and "PROBLEM tst-001: " in out and "PROBLEM tst-002: " in out, out
    # The table and the runs line of a clean corpus.
    with tempfile.TemporaryDirectory() as tmp:
        corpus = make_corpus(tmp, {"x.json": [SEL1, SEL2, SEL3]})
        code, out = quietly(lint.main, ["--corpus", corpus, "--runs"])
        assert code == 0, out
        assert "sel-001: 3 runs [1,2,3] [4,5,6] [7]" in out, out
        assert "sel-002: 1 run [1,2]" in out and "sel-003: 1 run [1]" in out, out
        assert "TOTAL" in out and "x.json" in out and "No problems." in out, out
        cells = [l for l in out.splitlines() if l.startswith("TOTAL")][0].split()
        assert cells[1:4] == ["3", "10", "%d" % sum(
            len(t["text"].split()) for s in (SEL1, SEL2, SEL3) for t in s["thoughts"])], cells


# ----------------------------------------------------------------------------------------------
# check.py as a program


def run_check(*args):
    p = subprocess.run([sys.executable, os.path.join(HERE, "check.py")] + list(args),
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True)
    return p.returncode, p.stdout, p.stderr


def test_check_program():
    with tempfile.TemporaryDirectory() as tmp:
        corpus = make_corpus(tmp, {"x.json": [SEL1, SEL2, SEL3]})
        expect_clean([t for _, t in lint.lint_corpus(corpus).problems])
        out, out_b = os.path.join(tmp, "out"), os.path.join(tmp, "out_b")
        write_json(os.path.join(out, "sel-001.json"), RUN1)
        write_json(os.path.join(out, "sel-002.json"), RUN2)
        write_json(os.path.join(out, "_summary.json"), {"ignored": True})
        write_json(os.path.join(out_b, "sel-001.json"), RUN1_B)
        write_json(os.path.join(out_b, "sel-002.json"), RUN2_B)
        code, stdout, stderr = run_check("--run", out, "--corpus", corpus, "--compare", out_b)
        assert code == 0, (stdout, stderr)
        assert "Sessions scored: 2, not run: 1" in stdout, stdout
        for name in ("_report.md", "_metrics.json"):
            assert os.path.isfile(os.path.join(out, name)), name
        with open(os.path.join(out, "_metrics.json"), encoding="utf-8") as f:
            metrics = json.load(f)
        assert metrics["sessions_scored"] == 2 and metrics["not_run"] == ["sel-003"]
        o = metrics["overall"]
        assert (o["thoughts"], o["written"], o["unwritten"], o["unfiled"]) == (9, 8, 1, 0), o
        assert (o["pt"], o["pt_kept"], o["pa"], o["pa_kept"]) == (1, 0, 12, 11), o
        assert o["kept_together"] == 0.0 and approx(o["kept_apart"], 11 / 12)
        assert approx(o["pair_agreement"], 11 / 13)
        # Per session (sel-001: 0 of 1 together, 10 of 11 apart; sel-002: no together pair, 1 of 1 apart).
        assert o["kept_together_per_session"] == 0.0 and o["kept_together_sessions"] == 1
        assert approx(o["kept_apart_per_session"], (10 / 11 + 1) / 2) and o["kept_apart_sessions"] == 2
        assert approx(o["pair_agreement_per_session"], (10 / 12 + 1) / 2)
        g = metrics["by_group"]
        assert approx(g["everyday"]["kept_apart_per_session"], 10 / 11) and g["everyday"]["kept_apart_sessions"] == 1
        assert g["traps"]["kept_together_per_session"] is None and g["traps"]["kept_apart_per_session"] == 1.0
        assert metrics["by_speaker"]["nik"]["pair_agreement_per_session"] == 1.0
        assert metrics["by_folder_kind"]["default"]["kept_together_per_session"] == 0.0
        assert (metrics["sessions"]["sel-002"]["kept_apart_per_session"] == 1.0
                and metrics["sessions"]["sel-002"]["kept_together_per_session"] is None)
        assert (o["mixed"], o["notes"]) == (1, 5) and approx(o["mixed_share"], 0.2)
        assert (o["folder_ok"], o["folder_top_ok"]) == (5, 6), o
        assert approx(o["folder_acc"], 5 / 8) and approx(o["top_acc"], 6 / 8)
        assert (o["f_kept"], o["f_else"], o["f_lost"], o["f_unwritten"]) == (3, 1, 1, 1), o
        assert (o["never_hits"], o["warn_hits"]) == (1, 1)
        assert sorted(metrics["by_group"]) == ["everyday", "traps"]
        assert sorted(metrics["by_folder_kind"]) == ["default", "two-level"]
        assert sorted(metrics["by_speaker"]) == ["maya", "nik"]
        one = metrics["sessions"]["sel-001"]
        assert one["lost_facts"] == 2 and one["mixed_notes"] == 1 and one["group"] == "everyday"
        assert metrics["rejection_reasons"] == [
            {"kind": "write", "reason": REASON[:40], "count": 2}]
        report = open(os.path.join(out, "_report.md"), encoding="utf-8").read()
        for heading in ("## Headline", "## By group", "## By speaker", "## By kind of folder list",
                        "## Sessions with an unfiled or unwritten thought",
                        "## Sessions with a mixed note", "## Forbidden and warning phrases",
                        "## The 25 sessions with the most lost facts",
                        "## The 15 most expensive sessions", "## Comparison with out_b",
                        "### Sessions whose lost facts or mixed notes differ"):
            assert heading in report, heading
        for label in ("Kept together, per session", "Kept apart, per session", "Pair agreement, per session"):
            assert report.count("| " + label) == 2, label  # headline and comparison
            assert label in stdout, label
        compared = [l for l in report.split("## Comparison with out_b")[1].splitlines()
                    if l.startswith("| Kept together, per session")]
        # This run 0.0% (1 session); the other run keeps sel-001's together pair: 100.0%.
        assert len(compared) == 1 and "0.0% (1 session)" in compared[0] and "-100.0 pp" in compared[0], compared
        assert '"tomatoes"' in report
        assert 'has the forbidden phrase "Monday"' in report
        assert 'has the warning phrase "transcript"' in report
        differing = report.split("### Sessions whose lost facts or mixed notes differ")[1]
        assert "sel-001" in differing and "sel-002" in differing, differing
        # --split uses split.json.
        write_json(os.path.join(corpus, "split.json"), {"seed": 140, "held": ["sel-002"]})
        code, stdout, _ = run_check("--run", out, "--corpus", corpus, "--split", "held")
        assert code == 0 and "Sessions scored: 1, not run: 0" in stdout, stdout
        code, stdout, _ = run_check("--run", out, "--corpus", corpus, "--split", "tune")
        assert code == 0 and "Sessions scored: 1, not run: 1" in stdout, stdout
        # Nothing run at all is an error and writes nothing.
        empty = os.path.join(tmp, "empty")
        os.makedirs(empty)
        code, _, stderr = run_check("--run", empty, "--corpus", corpus)
        assert code == 1 and not os.path.exists(os.path.join(empty, "_report.md")), stderr
        # --notes only prints.
        before = sorted(os.listdir(out))
        code, stdout, _ = run_check("--run", out, "--corpus", corpus, "--notes", "sel-001")
        assert code == 0 and sorted(os.listdir(out)) == before
        assert "THOUGHTS" in stdout and "NOTES" in stdout and "SCORES" in stdout
        assert "1 [Personal] A (voice, at 0s): Dentist is on Monday" in stdout, stdout
        assert "6 [Personal] E also A (voice" in stdout, stdout
        assert "note S1 | folder: Personal | thoughts: 1, 3" in stdout, stdout
        assert "Dentist and Tom's birthday" in stdout
        assert 'fact of thought 7 "tomatoes": lost_unwritten' in stdout, stdout
        assert "mixed note S1" in stdout


def main():
    test_pair_relations()
    test_note_form()
    test_fact_matching()
    test_copied()
    test_phone_time()
    test_scoring_of_one_session()
    test_per_session_means()
    test_plan_runs()
    test_split()
    test_lint()
    test_check_program()
    print("selftest OK")


if __name__ == "__main__":
    main()
