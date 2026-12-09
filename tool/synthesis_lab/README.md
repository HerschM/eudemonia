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
  prompts/subject_filing.json  the texts and worked cases of the subject filing, shared with the app (a unit test compares them)
  prompts/write_points.json  the texts of the points note form, shared with the app (a unit test compares them)
  labtext.py            the one rule for "this phrase occurs in this text", shared by all scripts
  lint.py               checks the corpus against SPEC.md
  make_split.py         writes corpus/split.json
  speak.py              speaks voice thoughts and transcribes them with the app's speech model (Section 6)
  check.py              scores one run against the corpus
  selftest.py           self-test of linter, split and checker (prints `selftest OK`)
  out/                  run results (git-ignored)
test/native/synthesis_corpus_host_eval_test.dart   the runner: real SynthesisEngine on the host llama.cpp library
test/native/support/corpus_replay.dart             pure helpers of the runner (run planning)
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
| `EUDAEMONIA_EVAL_PROFILE` | `qwen3_4b` (default) or `qwen3_1_7b`: the app's `SynthesisModelProfile` of that name, unchanged. |
| `EUDAEMONIA_EVAL_MODE` | `once` (default): all thoughts of a session in one run. `replay`: the runs the app's triggers would start (Section 3). |
| `EUDAEMONIA_EVAL_SPLIT` | `all` (default), `tune` or `held`; the last two read `corpus/split.json`. |
| `EUDAEMONIA_EVAL_IDS` | Optional. Comma-separated session ids or id prefixes (`grp-,trp-003`). |
| `EUDAEMONIA_EVAL_SHARD` | Optional `k/n`: only sessions whose position in the sorted id list has remainder `k` modulo `n`. For running several processes side by side. |
| `EUDAEMONIA_EVAL_SUBJECT` | Optional `on` or `off` (default): `on` runs the profile with subject filing (`SynthesisModelProfile.subjectNotes`, `IMPLEMENTATION.md` 4.E): one note per subject. Each result file records `subjectNotes`. |
| `EUDAEMONIA_EVAL_WRITE` | Optional `points` or `default` (default): `points` runs the profile with the points note form (`NoteStyle.points`, `IMPLEMENTATION.md` 4.F): the organised note as plain points, and as paragraphs for a long thought. Each result file records `writeForm`. |

A session whose output file already exists is skipped, so an interrupted pass can be continued.
The model is loaded once per process. Each session gets its own `SynthesisEngine` with its
speaker's folder list (`"folders": "default"` means the app's `defaultFolders`).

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
`PLAB_PORT` chooses the server (default 8178). Run them from inside `fastlab/`.

| Script | What it does |
|---|---|
| `pw.py <out> <question module> [quick\|tune\|ids] [key=value …]` | Pairwise subject filing (`IMPLEMENTATION.md` 4.E). The built design is `q_same1 body=focus focusmin=150 order=all max=4 lex=3 num=1 numfocus=1`. |
| `pair.py`, `roc.py`, `why.py` | Accuracy of a question on marked pairs; the model's confidence per pair; the kinds of mistake of a procedure. |
| `subj.py`, `mv.py` | Rejected forms: choosing a note by name (`p_subject`, `p_about`), a verdict for every note in one turn. |
| `file.py <out> <question module> … notes=pairwise\|gold\|each folders=<module> who=1 ex=N` | Notes, then a folder per note; folder text variants in `folders.py`, `fd_generic.py`, `fd_note.py`. |
| `write.py <out> <write module> … notes=gold\|file:<out>` | One note per group of thoughts, scored for facts and form (`w_today.py` is the app's organised prompt; `w_points*.py` are candidates). |
| `notes.py`, `show.py`, `trace.py`, `kinds.py`, `cost.py` | Reading results: notes with their thoughts, grouping against the marks, raw answers, folder accuracy by kind of list, phone-time estimate. |

`quick_ids.txt` is the quick subset of 53 tuning sessions. **A number from the fast lab is an
exploration figure**: the server is a newer llama.cpp build on the GPU. Measured 2026-12-05: the
same prompt text can get opposite, confident answers on the GPU and on the CPU (`brk-028`: `same`
with 98.6 % on Metal, `other` with 97.8 % with `-ngl 0` and on the app's engine). It is rare (2 of
about 600 decisions) and the totals agreed with the runner to within half a point, but single
decisions must not be compared across engines. Confirm a chosen design with the runner
(Section 2) before quoting it as final; add `-ngl 0` to the server command to check a
decision against the CPU arithmetic the app uses.

## 9. Review Pages (`review/`)

`review/build.py <run dir> [--list]` builds the user's review page from a run: Part A from fifteen
tuning sessions chosen by a fixed rule, Part B from `partb.py` (hand-written comparisons), Part C
from `partc.py` (decisions with their numbers), with `template.html`. The built
`note-review.html` is published as a private Artifact with a database; answers are stored in the
collection `round1`, one document per item id.
