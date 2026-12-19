# Synthesis Lab: Corpus Runner, Checker and Reports for the Note-Quality Experiment (TASK-140)

The lab measures what the app's synthesis engine really produces, with the phone's own language
models, over a large set of invented thoughts. It runs on the Mac only. It never touches a device
and holds no user data.

## 1. Layout

```
tool/synthesis_lab/
  corpus/SPEC.md        input specification (schema, writing rules, groups)
  corpus/speakers.json  invented speakers and their folder lists
  corpus/sessions/      one JSON array of sessions per file
  corpus/split.json     which sessions are held back (written by make_split.py)
  corpus/folder_lab.json  single thoughts marked for the standard folder list and for the speaker's own list
  corpus/divided/       36 further sessions in which one recording speaks about two or three matters (BRIEF.md, div_a.json, div_b.json, div_c.json), for fastlab/div.py (Section 8); not read by the runner, lint.py or check.py
  prompts/subject_filing.json  the texts and worked cases of the subject filing, shared with the app (a unit test compares them)
  prompts/write_checklist.json  the texts, word lists, patterns and worked cases of the checklist note form, of the spoken-correction rule and of the later-correction rule, shared with the app (a unit test compares them, Section 10)
  prompts/write_journal.json    the text, the strict requests and the length guard of the journal style, shared with the app (a unit test compares them, Section 10)
  prompts/style_journal.json, prompts/style_actionable.json  the system text, long-thought text and request of the journal style as it was before 2026-12-08 and of the actionable style, written by print_style.dart: the baselines of fastlab/w_style.py
  (prompts/write_points.json, the texts of the points note form, was deleted on 2026-12-08 when the points form became the checklist form; fastlab/w_points*.py keep that form's versions)
  labtext.py            the one rule for "this phrase occurs in this text", shared by all scripts
  lint.py               checks the corpus against SPEC.md
  make_split.py         writes corpus/split.json
  speak.py              speaks voice thoughts and transcribes them with the app's speech model (Section 6)
  check.py              scores one run against the corpus
  selftest.py           self-test of linter, split and checker (prints `selftest OK`)
  laya_lab.py           measures how well the small decision model Laya files thoughts into folders and onto notes (a measurement, not a product change; results in out/lab_laya_*)
  print_style.dart      prints a note style of the app (system text, long-thought text, request) as JSON: `dart run tool/synthesis_lab/print_style.dart <style id>`; the output is what fastlab/w_style.py reads from prompts/style_<id>.json
  fastlab/              prompt trials against a local model server, the judge and the lab versions of the texts (Section 8)
  review/               builds the review pages for the owner (Section 9); answers_round1.json and answers_round2.json are copies of the answers he gave
  benchmark/            one command that measures a model file on the tuning sessions of the corpus and appends a row to results.tsv (the table of every file measured so far); models.tsv holds the files' sources, sizes and SHA-256; the rule for adding sessions (benchmark/README.md)
  out/                  run results (git-ignored)
test/native/synthesis_corpus_host_eval_test.dart   the runner: real SynthesisEngine on the host llama.cpp library
test/native/support/corpus_replay.dart             pure helpers of the runner (run planning)
test/native/support/corpus_folders.dart            the folders of a corpus speaker as the runner gives them to the engine (Section 2)
integration_test/support/corpus_session_runner.dart  plays one corpus session through the engine and builds its result file; shared by the Mac runner and the on-phone timing test
integration_test/synthesis_run_timing_test.dart    on-phone timing of whole runs without and with kept readings (Section "Timing on the phone")
test/native/synthesis_filing_lab_host_test.dart    the filing lab: other ways to choose folder and note (Section 7)
test/native/support/filing_lab.dart                its prompts, grammars, parsers and note assignment
```

Python scripts use only the standard library and must run on Python 3.9.

## 2. The Runner

`test/native/synthesis_corpus_host_eval_test.dart` is skipped unless its environment variables
are set, so the normal test gate is unaffected.

| Variable | Meaning |
|---|---|
| `EUDAEMONIA_LLAMA_LIB` | Path of `libllama.dylib` built by `tool/build_llama_host.sh`. Required. |
| `EUDAEMONIA_LLAMA_MODEL` | Path of the model file. Required. |
| `EUDAEMONIA_CORPUS` | Path of the `corpus` folder. Required. |
| `EUDAEMONIA_EVAL_OUT` | Output folder, created when missing. Required. |
| `EUDAEMONIA_EVAL_PROFILE` | `qwen3_4b` (default) or `qwen3_1_7b`: the app's `SynthesisModelProfile` of that name. Since 2026-12-10 that already is what the app ships: the checklist note form for both and `subjectNotes` on for `qwen3_4b`; the two variables below are applied on top of it. |
| `EUDAEMONIA_EVAL_MODE` | `once` (default): all thoughts of a session in one run. `replay`: the runs the app's triggers would start (Section 3). |
| `EUDAEMONIA_EVAL_SPLIT` | `all` (default), `tune` or `held`; the last two read `corpus/split.json`. |
| `EUDAEMONIA_EVAL_IDS` | Optional. Comma-separated session ids or id prefixes (`grp-,trp-003`). |
| `EUDAEMONIA_EVAL_SHARD` | Optional `k/n`: only sessions whose position in the sorted id list has remainder `k` modulo `n`. For running several processes side by side. |
| `EUDAEMONIA_EVAL_SUBJECT` | Optional `on` or `off` (default `off`): sets `subjectNotes` of the profile to that value, whatever the shipped profile has (`IMPLEMENTATION.md` 4.E and 1.P). `on` is subject filing, one note per subject, as `qwen3_4b` ships; `off` is the grouping by folder and time of today's small model, also for `qwen3_4b`. Each result file records `subjectNotes`. |
| `EUDAEMONIA_EVAL_WRITE` | Optional `checklist` or `default` (default). `checklist` runs the profile with the checklist note form (`NoteStyle.checklist`, `IMPLEMENTATION.md` 4.F and 1.Q): the organised note as a title, an opening line, points and a `**To do**` list arranged in code, and as paragraphs for a long thought; **and** every corpus folder whose last path segment (after ` / `) is `Journal` gets the journal style as its default, because the corpus speakers' own folder lists carry no styles and the app's Journal folder writes diary entries (`test/native/support/corpus_folders.dart`). `default` leaves the profile as it is. Each result file records `writeForm`. **Since 2026-12-10 `default` is no longer "the form before the new notes"**: the shipped Qwen3 profiles already have the checklist form, so `default` and `checklist` differ only in the Journal folders, and the runner cannot produce the earlier `structured` form any more (the baselines `out/base_*` were run before that; to measure it again, use the commit before `8d3939e`). |
| `EUDAEMONIA_EVAL_READINGS` | Optional directory. The model's readings of the app's fixed instruction texts are kept there between sessions and between passes, as the app keeps them in its cache directory (`IMPLEMENTATION.md` 1.O and 4.D): the engine is built with `LLMConfig(promptReadingsDirectory: <dir>, promptReadingsBuildTag: 'eval')`. Each result file then says `readings: true` and each turn how many prompt tokens it restored from a file (`restoredPromptTokens`). Use a fresh directory for a cold pass. Without it nothing is kept or restored. |

A session whose output file already exists is skipped, so an interrupted pass can be continued.
The model is loaded once per process. Each session gets its own `SynthesisEngine` with its
speaker's folder list (`"folders": "default"` means the app's `defaultFolders`).

**Start the shards of `EUDAEMONIA_EVAL_SHARD` one after the other**, each once the one before it has built and is running its sessions, not all at the same moment: three `flutter test` processes started together can fail in the build with `install_name_tool: can't open file .../build/native_assets/macos/objective_c.dylib` (seen on 2026-12-10, `TASKS.md` TASK-140, when one of three shards was lost). A shard that failed that way ran no session; start it again alone.

## 3. Replay Mode: the Runs the App Would Start

Thoughts reach the engine in the app a few at a time. Replay mode reproduces that with the app's
default triggers: a run starts 20 seconds after a thought when at least 3 thoughts that no run
has tried are waiting and no further thought arrives in those 20 seconds; otherwise 15 minutes
after a thought when at least one untried thought is waiting and none arrives in those 15
minutes. A run is treated as instantaneous. A run takes every waiting thought that fewer than 3
runs have tried. Notes committed by earlier runs are passed to the engine as existing sessions.
A thought the engine could not file, and the new thoughts of a note it could not write, stay
waiting.

## 4. Runner Output

One file `<out>/<session id>.json` per session:

```json
{
  "id": "grp-003",
  "mode": "replay",
  "profile": "qwen3_4b",
  "model": "qwen3-4b.gguf",
  "runs": [
    {
      "index": 1,
      "at": 285,
      "thoughts": [1, 2, 3, 4],
      "turns": [
        {"kind": "organise", "promptTokens": 512, "reusedPromptTokens": 0, "outputTokens": 17, "ms": 2100, "hitOutputCap": false, "text": "1: Journal\n2: Personal ..."},
        {"kind": "write", "promptTokens": 730, "reusedPromptTokens": 12, "outputTokens": 96, "ms": 5200, "hitOutputCap": false, "text": "**...**"}
      ],
      "rejections": [{"kind": "write", "thoughts": [3], "reason": "the note leaves out thought(s) [1]"}],
      "unfiled": [],
      "unwritten": []
    }
  ],
  "notes": [
    {"key": "S1", "folder": "Journal", "style": "organised", "thoughts": [1, 3, 4], "text": "**...**", "createdInRun": 1, "lastWrittenInRun": 1}
  ],
  "unfiled": [],
  "unwritten": [],
  "seconds": 9.4
}
```

`kind` is `organise` for a turn with a grammar and `write` otherwise. `unfiled` and `unwritten`
at the top level are the thoughts that are in no note after the last run. `<out>/_summary.json`
holds the settings of the pass and its totals.

Each result file also records `subjectNotes`, `writeForm` and `readings` (Section 2), and each
turn `restoredPromptTokens` (the prompt tokens restored from a kept reading; 0 without
`EUDAEMONIA_EVAL_READINGS`). The fast lab's `write.py` writes a result file with the same
fields plus, for each note, `raw`: the model's reply before the code arranged it (so that a
change in code can be tried without the model, `rearrange.py`, Section 8).

## 5. The Checker

`python3 tool/synthesis_lab/check.py --corpus tool/synthesis_lab/corpus --run <out> [--split tune|held|all] [--compare <other out>]`
writes `<out>/_report.md` and `<out>/_metrics.json`.

| Metric | Definition |
|---|---|
| Thoughts written | Share of thoughts that are in a note after the last run; the rest are `unfiled` or `unwritten`. |
| Folder accuracy | A written thought counts when its note's folder is one of its accepted folders. For two-level lists also the top-level accuracy (the part before ` / ` matches). Reported per kind of folder list. |
| Grouping | Over all pairs of written thoughts of a session: pairs marked together that share a note, pairs marked apart that do not, and the two combined. Either-way pairs are left out. Also: notes that mix letters, labels spread over several notes. |
| Facts | A fact is kept when one of its spellings occurs in the note that holds its thought; kept elsewhere when only another note of the session has it; otherwise lost. |
| Forbidden words | `never` phrases and general warning phrases (a refusal, talk about "the speaker" or the transcript) found in a note. |
| Form | Title present and its length, catch-all titles, headings, bullets, headings with a single bullet, bullets of several sentences, leftover fillers, bullets that start with `I need to` or `I think`, number words left as words, the share of the note copied word for word from the thoughts, note length against spoken length. |
| Cost | Turns, prompt, reused and output tokens, seconds on the Mac, and an estimate of the seconds on the Pixel 7a from the measured reading and writing speeds of Qwen3 4B. |

All metrics are reported overall, per group, per speaker and per kind of folder list, with a list
of the worst sessions for each.


## 6. Speech Pass (`speak.py`)

Invented thoughts are typed, real thoughts are transcripts. `speak.py hear` speaks the voice
thoughts of a share of the sessions with macOS voices and transcribes the audio with the model
the app ships (Parakeet v2 int8 through sherpa-onnx, same options as the app); `speak.py apply`
puts each transcript into the thought's `text` and keeps the writer's words in `said`;
`speak.py refact` gives every key fact of a transcribed thought the spelling the transcript has
for it and drops a fact whose detail the transcript destroyed, because a note can only keep what
it was given. `hear` needs a Python environment with `sherpa-onnx==1.13.8` and `numpy` (see the
top of the file); the other two commands need only Python 3.9.

## 7. Filing Lab

`test/native/synthesis_filing_lab_host_test.dart` takes the runner's variables plus
`EUDAEMONIA_LAB_VARIANT`:

| Variant | What it does |
|---|---|
| `target` | One turn per batch; for each thought the model answers with the letter of a note in progress, `with N` (the note of an earlier thought of the batch) or `new Folder`. |
| `twostep` | Today's folder turn, then one grouping turn per folder (`A`, `with N` or `new`). |
| `single` | Two phases per run. First one small turn per thought, in time order: the notes it could join are shown oldest first, each by its first words, with letters and lines fixed for the run, and the model answers a letter or `new`. Then today's folder turn, in batches, chooses the folder of every note created in the run. |
| `label` | Two phases per run, the second as in `single`. First one turn per thought, in time order: the model is shown the thoughts of the notes it could join as one running list, each with the letter of its note, then the current thought, and answers the next letter (a used one or the next unused one). Same result format as `single`. Reads `EUDAEMONIA_LAB_LIST_WORDS` (words of an earlier thought, default 30), `EUDAEMONIA_LAB_CURRENT_WORDS` (words of the current thought, default 150) and `EUDAEMONIA_LAB_MAX_LISTED` (earlier thoughts after which the list is cut to the most recent `MAX_LISTED - 10`, default 40). |
| `subject` | Two phases per run, the second as in `single` with each note offered as `<name>: <its thoughts>`. First one turn per thought, in time order, also when no note is open: every note has a short name, the notes it could join are shown by name and the first words of their first thought, and the model answers the name of a note or `New:` and a name of its own. Same result format as `single`, plus the `name` of each note. Reads `EUDAEMONIA_LAB_SEED_WORDS` (words of a note's line, default 20 here) and `EUDAEMONIA_LAB_HINT` (`on` by default; `off` leaves out the line about the note the thought before went to). |
| `folders` | Today's folder turn over `corpus/folder_lab.json` with three lists per speaker (the standard four, the speaker's top level, the speaker's whole two-level list); writes `folders.json`. |

`target` and `twostep` write the runner's result format with empty note texts, so `check.py`
scores their folder accuracy, grouping and cost; its fact and form numbers mean nothing there.
`single` writes the same format and also reads `EUDAEMONIA_LAB_SEED_WORDS` (words of a note's line
in the notes block, default 30) and `EUDAEMONIA_LAB_FOLDER_WORDS` (words of a note in the folder
turn, default 80).

## 8. Fast Lab (`fastlab/`): Prompt Trials on a Local Model Server

A pass of the runner takes hours on a busy Mac. For exploring prompts the same model files run in
Homebrew's `llama-server` (Metal), which answers a few hundred short questions per minute:

    llama-server -m models/eval/qwen3-4b.gguf --host 127.0.0.1 --port 8178 -c 8192 -ngl 99 --parallel 1 -t 2
    llama-server -m models/eval/qwen3-1.7b.gguf --host 127.0.0.1 --port 8179 -c 8192 -ngl 99 --parallel 1 -t 2

The scripts send raw prompts with the app's ChatML no-thinking wrapping, temperature 0 and the
app's grammars, write the runner's result format into `out/<name>/` and score it with `check.py`.
`PLAB_PORT` chooses the server (default 8178); `PLAB_STYLE` chooses the style `w_style.py` reads (default `journal`). Run them from inside `fastlab/`.

| Script | What it does |
|---|---|
| `pw.py <out> <question module> [quick\|tune\|ids] [key=value …]` | Pairwise subject filing (`IMPLEMENTATION.md` 4.E). The built design is `q_same1 body=focus focusmin=150 order=all max=4 lex=3 num=1 numfocus=1`. |
| `pair.py`, `roc.py`, `why.py` | Accuracy of a question on marked pairs; the model's confidence per pair; the kinds of mistake of a procedure. |
| `subj.py`, `mv.py` | Rejected forms: choosing a note by name (`p_subject`, `p_about`), a verdict for every note in one turn. |
| `file.py <out> <question module> [quick\|tune\|ids] [key=value …]` | Whole filing: pairwise notes, then a folder per note. `notes=pairwise\|gold\|each` (gold: the marked notes; each: every thought alone, the folder turn as today), `folders=today\|<module with DEFAULT and system(folders)>` (folder text variants in `folders.py`, `fd_generic.py`, `fd_note.py`), `who=1`, `ex=N`, `only=default`, `batch=N`; `descfile=<json> descform=k\|s\|names` (the folder descriptions as a user would type them: keywords, sentences or none); `desc=g2\|g3\|w3\|w4` (the starter folders with neutral descriptions, and with the line the owner gives about their work in the introduction, as keywords `w3` or as a sentence `w4`, read from `workfile=<json>`). |
| `write.py <out> <write module> [quick\|tune\|ids] [key=value …]` | One note per group of thoughts, scored for facts and form. `notes=gold` (the marked groups, default) or `file:<out>` (the groups of an earlier filing result); `only=journal` (Journal notes only); `checks=1` runs the app's reply checks, piece path and retries (`checks.py`); `long=<module>` names the long-thought text and `route=long` chooses it first for a turn with a long thought. A module that has `second_try(note, texts)` gets the one strict second try of the app; a module that has `arrange` has its reply arranged by code, and the reply as written is kept in the result (`raw`). Modules: Section 10. |
| `notes.py`, `show.py`, `trace.py`, `kinds.py`, `cost.py` | Reading results: notes with their thoughts, grouping against the marks, raw answers, folder accuracy by kind of list, phone-time estimate. |
| `w_todo1.py` … `w_todo11.py` | The checklist note form the owner chose on 2026-12-07 ("Two notes, with a checklist"): a title, an opening line, points and the things still to do as boxes under `**To do**`. Eleven versions (the docstring of each says what it changed): 1 the model writes everything; 2 the model marks the tasks; 3 the model writes tasks as short instructions and **code** recognises them (`task_text`) and arranges the note (`arrange`); 4 the model marks (rejected); 5 a thing to do gets a point of its own; 6 a second example, a currency rule, any sentence of a point may be the task; 7 more verbs and clauses; 8 an unsaid currency sign is taken off in code; 9 a label before a colon is no task, a done-word point is none, a spoken correction left in gets one strict second try (`second_try`); 10 clauses split at a colon again and a correction by a later thought repaired in code (`later.py`); **11 = the text of 10 for the model, and in code what the owner marked in the second review (2026-12-09)**: obligations with another subject ("must", "has to", "needs to"), "I need <thing>", an instruction in the middle of a sentence or after a comma, more verbs, "I have to stop …" is none, an unsaid currency word is taken off like a sign, the first point is the opening line only when it has at least five words. |
| `w_journal1.py` … `w_journal5.py` | The journal style the owner chose on 2026-12-07 (`b-journal`): a diary entry in the speaker's own voice. Versions 1 to 3 change the text (mending, guard against additions); 4 adds the length guard in code (`too_long`, `user_strict`: one strict second try for an entry longer than the thoughts allow); **5 also gives a correction left in the entry the strict second try**. |
| `w_app2.py` … `w_app6.py` | The texts as the app uses them by folder: the journal text for a folder named `Journal` (last path segment, any case), the checklist form for every other folder; paragraphs for long thoughts come from `write.py`'s `long=`. `w_app6.py` = `w_todo11.py` + `w_journal5.py`; `w_app2` to `w_app5` are the earlier pairs. |
| `w_style.py` | A style of the app as it is in `note_style.dart`, read from `prompts/style_<id>.json` (written by `print_style.dart`; `PLAB_STYLE`, default `journal`): the baseline against which the journal and the actionable text were judged. |
| `w_points.py` … `w_points12.py`, `w_para.py`, `w_para2.py`, `w_today.py`, `w_today_long.py` | The earlier candidates: the points form (versions 1 to 12; version 11 is the one `IMPLEMENTATION.md` 4.F describes), the long-thought paragraph text (`w_para2.py` is the one the checklist form still uses), today's organised text and its long-thought text (`note_style.dart`). |
| `cues.py`, `later.py` | The two corrections in code: `cues.py` finds a correction the speaker made while talking that is still in the note ("twelve percent, no, fifteen", "sorry, the 19th") and holds the strict request of its second try; `later.py` applies a correction given by a later thought ("Thursday at 3, not 2") to the line where the old value still stands. Both are ported to the app (Section 10). |
| `checks.py`, `lost.py`, `form.py`, `form2.py` | `checks.py`: the app's acceptance checks of a write reply (`synthesis_prompts.dart`, `synthesis_engine.dart` `_writeTurn`), ported with the values of the Qwen3 4B profile. `lost.py <out> [tune\|all]`: every marked fact the checker counts as lost, for a reader to decide whether it is really missing, changed or only reworded (the automatic fact check counts about a third of good rewordings as losses). `form.py`: the shape of the notes of a write run. `form2.py`: the shape of notes in the checklist form (how many have each part, how often the form is broken). |
| `judge.py`, `JUDGE.md` | Judged comparison of notes. `judge.py make <out> [quick\|tune\|ids] [chunk=35]` writes `out/<name>/_judge_in_<k>.json`: every note of the run with the thoughts it was written from, in chunks for readers who apply the rubric `JUDGE.md` (written from the owner's marks in his first review: nothing lost, nothing added, a correction applied silently, grammar mended, nothing twice, every thing to do a `- [ ]` line); `judge.py sum <out>` adds up the readers' files `_judge_out_<k>.json`. The readers are subagents; different readers differ a little, so a small difference between two runs is noise. |
| `rearrange.py <from out> <to out> <module>` | Applies a module's `arrange` to the notes of an earlier run without asking the model again (the reply as written is rebuilt from the stored `raw`): for changes that are in code only. |
| `div.py <method> [key=value]` | Can the model find where one recording moves from one matter to another? Inputs: `corpus/divided/` (thoughts with `parts` are the positives; the other thoughts of 40 words or more and a sample of long single-matter thoughts of the tuning split are the negatives). Methods: `pair` (the same-matter question of the app asked sentence by sentence, `win=1\|2`), `pair2` (`pair` with `win=1`, then parts under `minsent` sentences or `minpart` words are joined to a neighbour and each remaining cut is confirmed by asking the question of the whole parts; `confirm=0` switches that off), `cut` (one turn per recording: numbered sentences, the reply is `one` or the numbers of the sentences that start a new matter); `minwords=N` (default 40). Prints, for positives, how many recordings are cut exactly right and how many of the true cuts are found, and, for negatives, how many are wrongly cut. Not built into the app (the owner, 2026-12-09: after launch; `IMPLEMENTATION.md` 4.F). |

**Folder-filing variants of `file.py` (`folders.py`, `fd_note.py`).** `folders.DEFAULT` is the app's starter folder list with the neutral descriptions it has had since 2026-12-10 (user decision 2026-12-09 `fold-start`; the same texts as `fd_note.G3` and as `defaultFolders` in `folder_definition.dart`); the list before that is kept as `folders.DEFAULT_BEFORE_2026_12_10`. `desc=` needs `folders=fd_note` and applies only to the speakers whose folder list is `"default"`: `desc=g2` and `desc=g3` use `fd_note.G2` (an earlier neutral list) and `fd_note.G3` (the shipped one); `desc=w1` and `desc=w2` build the Work description from the speaker's persona sentence (`fd_note.personal`; `w2` is the shorter one); `desc=w3` and `desc=w4` are `G3` with the line the user gives about their work added to the Work description, as keywords (`w3`) or as a sentence (`w4`), read from `workfile=<json>` (one entry per speaker, `{"Work": {"k": <keywords>, "s": <sentence>}}`); `desc=w5` is `G3` with the Work description of the built wording (`workDescriptionWith` in the app), the line taken from the same `workfile` by `form=` (the entry of the `Work` object: default `k`; the code names `k` and `s`) and the wording by `tpl=1..5` (default 1, which is the app's wording; 2 to 5 are variants that were tried, 2 and 3 short enough for a line of 50 characters within the app's earlier limit of 200); `desc=w7` is that general wording without any line from the user (to tell the line from the wording). Results are summarised by `kinds.py <run names…>`: the folder accuracy of each named run in `out/`, overall and by kind of folder list and by speaker, read from the `_metrics.json` that `check.py` wrote.

**What the fast lab no longer matches in the app.** `checks.py` still cuts a long thought greedily (`split_sentences`) and joins pieces by the points-form rule (`join`); the app cuts into parts of equal size (`splitAtSentenceEnds`, built 2026-12-10) and joins the checklist form's pieces with one `**To do**` section (`joinChecklistNotes`). A fast-lab write run with `checks=1` therefore differs from the app for a thought over the write limit and for a session written in pieces; the runner (Section 2) is the reference for those.

`quick_ids.txt` is the quick subset of 53 tuning sessions. **A number from the fast lab is an
exploration figure**: the server is a newer llama.cpp build on the GPU. Measured 2026-12-05: the
same prompt text can get opposite, confident answers on the GPU and on the CPU (`brk-028`: `same`
with 98.6 % on Metal, `other` with 97.8 % with `-ngl 0` and on the app's engine). It is rare (2 of
about 600 decisions) and the totals agreed with the runner to within half a point, but single
decisions must not be compared across engines. Confirm a chosen design with the runner
(Section 2) before quoting it as final; add `-ngl 0` to the server command to check a
decision against the CPU arithmetic the app uses.

## 9. Review Pages (`review/`)

`review/build.py <run dir> [--list] [--audio DIR] [--out FILE] [--round 2 --today DIR [--wav DIR]]`
builds the user's review page from a run.

- **Round 1** (the default; finished, its output must not change): Part A from fifteen tuning
  sessions chosen by a fixed rule, Part B from `partb.py` (hand-written comparisons), Part C from
  `partc.py` (decisions with their numbers), with `template.html`. The built `note-review.html` is
  published as a private Artifact with a database; answers are stored in the collection `round1`,
  one document per item id (a copy: `review/answers_round1.json`).
- **Round 2** (`--round 2`): the second page, `template2.html`, for the new notes. `<run dir>` is the
  run that wrote them (`out/app3_tune`, later `out/app5_tune`); `--today DIR` is the run of what the app
  wrote before (`out/base_4b_replay`), shown folded under each session. Forty sessions: the fifteen of
  round 1, then twenty-five by the fixed rule `choose_round2()`; `--list` prints the forty and stops.
  `--audio DIR` holds `<session>_<n>.mp4` players for the computer-voice thoughts (the clips are
  converted from `--wav DIR`'s `<session>_<n>.wav` with `afconvert` on macOS when missing; the file is
  named `.mp4` because the page host serves `.mp4`, not `.m4a`). Writes `note-review-2.html` beside
  `build.py` unless `--out` names another file. Answers are stored in the collection `round2`, one
  document per session id plus `overall` (a copy: `review/answers_round2.json`).

## 10. Reference Modules of the App's Texts and Code, and the Fixtures and Tests That Pin Them

The app's note texts, and the code that arranges notes and recognises corrections, are written in
Python first (the fast lab), measured there, and then ported to Dart. A fixture in `prompts/` holds
the texts, lists, patterns and worked cases once; a Dart test compares the app with it, so that a
change on one side breaks a test until the other side follows. No script in the repository writes
`write_checklist.json` or `write_journal.json`: they are written from the reference modules below and
must be written again when a reference module changes. The current reference for the app (2026-12-10)
is `fastlab/w_todo11.py` (checklist form), `fastlab/w_journal5.py` (journal style), `fastlab/later.py`
and `fastlab/cues.py` (the two corrections in code), joined by folder in `fastlab/w_app6.py`.

| Part of the app | Reference in the lab | Fixture in `prompts/` | Dart (`lib/features/synthesis/domain/`) | Test that compares them |
|---|---|---|---|---|
| Subject filing: question, folder text of a new note, excerpt and word rules | `q_same1.py` (built design: `q_same1 body=focus focusmin=150 order=all max=4 lex=3 num=1 numfocus=1`), `pw.py`, `fd_note.py` | `subject_filing.json` | `subject_prompts.dart` (`subject_filing.dart` runs them) | `test/features/synthesis/subject_prompts_test.dart` |
| Checklist text and long-thought text | `w_todo11.py` (`SYSTEM`, the text of version 10), `w_para2.py` | `write_checklist.json`: `system`, `request`, `longSystem`, `longRequest`, `longThoughtWords`, `slipStrictRequest` | `checklist_prompts.dart` | `checklist_prompts_test.dart` |
| Task recognition and arranging of a reply into the note | `w_todo11.py` (`task_text`, `arrange`, the currency rule) | `write_checklist.json`: the lists `verbs`, `notSecond`, `notWill`, `notObliged`, `moneyWords`; the patterns `donePattern`, `leadPattern`, `firstPersonPattern`, `obligedPattern`, `participlePattern`, `narrationPattern`, `needThingPattern`; `openingMinWords`; the cases `taskCases`, `arrangeCases`, `currencyCases` | `checklist_arrange.dart` with `python_pattern.dart` (reads the lab's patterns the way Python does) | `checklist_arrange_test.dart` (runs every case) |
| A spoken correction left in a reply, and its strict second try | `cues.py` | `slipPattern`, `slipCases`, `slipStrictRequest` | `spoken_slip.dart` | `spoken_slip_test.dart` |
| A correction by a later thought | `later.py` | `laterPatterns`, `laterCases` | `later_corrections.dart` | `later_corrections_test.dart` |
| Journal style: text, request, strict requests, length guard | `w_journal5.py` | `write_journal.json` | `note_style.dart` (the `journal` spec) | `journal_style_test.dart` |
| Which text by folder | `w_app6.py` | none: the Journal folder's default style is data (`defaultFolders`) | `folder_definition.dart`, `synthesis_engine.dart` | `folder_settings_test.dart`, `synthesis_engine_test.dart` |
| The old styles as baselines | `w_style.py` | `style_journal.json`, `style_actionable.json` | none | none: they are the app's texts of 2026-12-08, kept to judge new texts against |

The ports were also checked against the Python by differential tests (random and worked inputs, no
difference found, `IMPLEMENTATION.md` 4.F). Dart reads patterns differently from Python (`\d`, `\b`,
`\s`, `strip`, string indices), which is why `python_pattern.dart` exists; a pattern added to a
fixture must be one that the port reads the same way.

## Timing on the phone (`integration_test/synthesis_run_timing_test.dart`, 2026-12-10)

The same session runner on the phone, through `LLMService` as the app's run uses it, with the shipped profile as it is (Qwen3 4B: subject filing and the checklist form). It plays every pushed session in replay mode twice: pass `off` keeps no reading, pass `on` keeps the readings of the fixed instruction texts in a folder of its own (`synthesis_timing_readings` in the app's cache directory, deleted before and after; never the app's `prompt_readings`). It opens no database. Only tuning-split sessions go to the phone.

1. The phone must hold a build with the debug signature (a `flutter drive` build replaces the installed app; with another signature the Flutter tool uninstalls the app and its data). The model file must be in the app's files folder (`/sdcard/Android/data/org.hashilabs.eudaemonia/files/qwen3-4b.gguf`; the Mac's `models/eval/qwen3-4b.gguf` is the catalogue file).
2. Push the input and let the app write next to it:
   `adb shell mkdir -p <files>/synthesis_eval/timing/sessions`, `adb push <corpus>/speakers.json <files>/synthesis_eval/timing/speakers.json`, `adb push <a json list of sessions> <files>/synthesis_eval/timing/sessions/`, `adb shell chmod -R 777 <files>/synthesis_eval`.
3. `adb shell svc power stayon true` (put `settings put global stay_on_while_plugged_in` back to its earlier value afterwards), then
   `~/flutter/bin/flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/synthesis_run_timing_test.dart -d <device> --keep-app-running`
   (`--dart-define=TIMING_PROFILE=qwen3_1_7b` and `TIMING_MODEL=<file>` choose another profile and model). Three sessions of 14 thoughts took 36 minutes.
4. `adb pull <files>/synthesis_eval/timing <dir>`: `timing_summary.json` (every run's milliseconds, turns and tokens; per pass the load time, memory, thermal state and the readings' size) and `out_off/`, `out_on/` in the Mac runner's format. Then install the normal build again (`adb install -r`) and remove `<files>/synthesis_eval`.

Two traps met on 2026-12-10: (a) what the app writes belongs to its own user and group, which `adb` cannot read; the test now opens its results to every user when it ends, and `--dart-define=TIMING_EXPORT_ONLY=true` does only that for the results of an earlier run (it runs and deletes nothing); (b) a profile build's log shows no `SYN_TIMING|` lines (a debug build's does), so read the figures from `timing_summary.json`. `adb shell run-as` cannot reach the folder even with a debuggable build.

Result of 2026-12-10 (Pixel 7a, screen on, `evd-007`, `evd-026`, `msy-005`): 215 s per run without kept readings, 135 s with them; replies identical in both passes; `check.py`'s on-screen estimates 7 % and 11 % low (`IMPLEMENTATION.md` 4.D).
