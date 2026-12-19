# Synthesis Benchmark: One Command per Model File, One Growing Table of Results

The benchmark answers one question the same way every time: **how well does this model file file
thoughts into notes and folders and write the notes, compared with every file measured before?**
It was set up on 2026-12-19 (user request: "keep all the test examples properly in a place so that
we can keep using it as a benchmark for future and keep growing it"). It runs on the Mac only,
never touches a device and holds no user data.

## 1. What the Benchmark Consists Of (Examples, Fixed Procedure, Results Table)

| Part | Where | What it is |
|---|---|---|
| The examples | `../corpus/` | 249 invented sessions with 1,354 thoughts in 18 files (`sessions/`), each thought marked with its note and its accepted folders, each session with the facts its notes must keep and the phrases they must never contain (`SPEC.md`). 174 sessions are for tuning, 75 are held back (`split.json`). |
| The quick set | `../fastlab/quick_ids.txt` | 53 of the 174 tuning sessions, for a first look in a few minutes. |
| The owner's reading | `../review/answers_round1.json`, `answers_round2.json`, `../fastlab/JUDGE.md` | What the owner marked in his two reviews of written notes. `JUDGE.md`, the rubric for a judged reading (`judge.py`), was written from the first review; the second review's marks went into the checklist form's rules in code (`fastlab/w_todo11.py`). |
| The procedure | `bench_model.sh` | The fast lab's whole path with the design the app ships for its larger model: the filing, then the writing of the notes that filing made, each scored by `../check.py` (`../README.md` Sections 5 and 8). |
| The results | `results.tsv` | One row per run, appended by the script. Never edited by hand except to remove a run that was broken off. |
| The files measured | `models.tsv` | Source (`<Hugging Face repository>@<commit>`; the file there is `<model>.gguf`), size in bytes and SHA-256 of every model file in the table, so a run can be repeated on the same file: download it at that commit and compare the SHA-256 (`shasum -a 256`). The files themselves are not in the repository (`models/eval/` in the main folder, git-ignored; the two shipped files are there as `qwen3-4b.gguf` and `qwen3-1.7b.gguf`). |

Other example sets of the lab are not part of the benchmark's table yet: `../corpus/divided/` (one
recording about several matters, for `../fastlab/div.py`), `../corpus/folder_lab.json` (single
thoughts for the folder question, `../README.md` Section 7), `../fastlab/ptr_cases*.json`. They stay where they are and can be added as
further procedures.

## 2. Running It

```
tool/synthesis_lab/benchmark/bench_model.sh <model.gguf> [quick|tune] [revision] [note]
```

It needs Homebrew's `llama-server`, Python 3.9 or later, `git`, `curl` and `pgrep`. It starts and
stops its own server and refuses to start while another `llama-server` runs (exit code 3; 2 for a
wrong subset or a missing file, 4 when the server does not start). To repeat a row exactly, use
the server build in its `server` column.

- **Subsets.** `quick` is the 53 sessions of `../fastlab/quick_ids.txt`. `tune` is the 174 tuning
  sessions for the filing and the 171 of them without the `str-` stress sessions for the writing
  (`../fastlab/write.py` leaves those out); the row's `sessions` is the filing's count. The script
  accepts nothing else, and refuses to run when an id of `quick_ids.txt` is held back: **the 75
  held-back sessions are never run here.** They are for one final check of one chosen candidate,
  so that the choice is not fitted to them (for that check, `file.py` and `write.py` take a list
  of ids as their third argument, and `check.py --split held` scores it).
- **Time.** `quick`: about 6 minutes for Qwen3 4B `Q4_K_M` on a quiet Mac; 14 to 17 minutes were
  measured for the Qwen3.5 4B files while the Mac was busy. `tune` has 174 sessions instead of 53,
  the large `str-` sessions among them, and takes correspondingly longer.
- **What it writes.** One row appended to `results.tsv` in the checkout (a repeat adds a second
  row; a run that produced no figures adds none), and under `../out/` (git-ignored) the logs
  `bench_logs/<run>/{server,file,write}.log` and the lab's result folders `<run>_file/` and
  `<run>_write/` with `_report.md` and `_metrics.json`.
- **Environment.** `BENCH_NAME=<name>` replaces the file's own name in the row; `PLAB_PORT` is the
  server's port (default 8178).

The run is deterministic (temperature 0, no seed sent): four files were measured twice on
2026-12-19 and gave identical figures.

## 3. The Columns of `results.tsv`

| Column | Meaning |
|---|---|
| `date`, `model`, `MB`, `revision` | When, which file (name without `.gguf`, or `BENCH_NAME`), its size in millions of bytes, where it came from. |
| `subset`, `sessions` | `quick` or `tune`, and how many sessions were scored. |
| `corpus` | The git id of `../corpus/` at the run (`git rev-parse --short HEAD:tool/synthesis_lab/corpus`), with `+` when `corpus/` or `fastlab/quick_ids.txt` had uncommitted or untracked changes. Rows are comparable only when `subset`, `sessions` and `corpus` agree; rows with `+` cannot be compared at all. |
| `server` | The `llama-server` build. |
| `folder right` | Share of written thoughts (not of all thoughts) whose note is in a folder accepted for the thought. |
| `kept together`, `kept apart`, `pair agreement` | Over the pairs of written thoughts of a session whose marks decide it: marked the same note (kept together: they share a note), marked different notes (kept apart: they share none), and both combined. Either-way pairs (`A1` with `A2`, or covered by `also`) are left out. |
| `mixed notes` | Share of notes that hold thoughts of two or more different marked notes (different letters; `A1` with `A2` is not mixed, thoughts with `also` are ignored). |
| `thoughts written` | Share of thoughts that are in a note at the end. |
| `replies rejected` | Replies of the model that the app's checks refused in the writing step (the count on the first line of `write.log`: every refused reply, those of a retry and of the pieces of a long thought included; the report's own line of that name counts something else and is 0 in the fast lab). |
| `facts lost` | Share of marked facts of written thoughts that no note of the session holds (facts of unwritten thoughts are not counted here, so read it together with `thoughts written`). The automatic check counts about a third of good rewordings as losses (measured on Qwen3 4B), so compare it between rows and do not read it as an absolute. |
| `forbidden phrases` | Phrases marked `never` that were found in a note. A small count: a difference of one or two is noise. |
| `filing s`, `writing s` | Seconds on the Mac for each step. They depend on what else the Mac is doing. |
| `read tok/s`, `write tok/s` | Reading and writing speed over the whole run, from the server's own timing lines (Metal on the Mac: relative only, not a phone's speed). |
| `note` | Free text. |

## 4. What a Row Does and Does Not Say

- These are **fast-lab figures**: a newer llama.cpp on the Mac's GPU, with the lab's port of the
  app's checks (`../README.md` Section 8, "What the fast lab no longer matches in the app"). They
  compare files with each other. A figure to quote for the app comes from the runner on the app's
  own engine (`../README.md` Section 2).
- The procedure is the larger model's (subject filing). The app's smaller model files its
  thoughts another way (by folder and time, `subjectNotes` off), so its row shows what that
  model does with the larger model's procedure, not what the app does with it.
- The prompts were written and tuned on Qwen3 4B, and `../fastlab/core.py` wraps every prompt
  in ChatML with an empty thinking block, whatever the model. Another model family may need its
  own wrapping and its own prompt work before it shows its best.
- No single column decides. `folder right` and the three grouping columns measure different
  steps; a row whose `thoughts written` is below 100% has weaker write-step columns than they
  look. The reference rows are the two shipped files.
- A model that passes here is still unmeasured for speed, memory and heat on a phone, and unread
  by a person. Those are later steps (the plan is in `TASKS.md`).

## 5. Growing the Benchmark (Rule for Adding Sessions)

1. Write new sessions by `../corpus/SPEC.md`, as a new file in `../corpus/sessions/` or added to a
   file of their group. **Invented text only**: nothing from the owner's or any user's recordings,
   notes or review pages, not even reworded.
2. `python3 tool/synthesis_lab/lint.py` must pass, and `python3 tool/synthesis_lab/selftest.py`
   must print `selftest OK`.
3. Extend the split with `python3 tool/synthesis_lab/make_split.py --force`. The choice depends
   only on a session's id and its group, so sessions of other groups do not move; adding to an
   existing group can move a session of that group across the line. Look at the diff of
   `split.json`: a session that was already used for tuning must not become held back unseen, and
   a held-back session that moves to tuning is no longer a fair final check. Prefer a new group
   for a new kind of session (a new `group` name with its id prefix, added as a row to
   `../corpus/SPEC.md` Section 7; the split goes by the `group` field, and a group of fewer than
   three sessions has none held back). After `--force`, also make sure no id of
   `../fastlab/quick_ids.txt` is now held back (`bench_model.sh` refuses to run otherwise). New
   tuning sessions are in `tune` at once and in `quick` only when added to that list.
4. A case the app got wrong for a real user is added as an **invented** session that shows the
   same difficulty, with its `watch` field saying what it guards against.
5. After the corpus changes, run the two shipped files again (`quick` and `tune`), so the table
   has rows with the new `corpus` id to compare new candidates with. Old rows stay.
6. Commit the corpus change, the new rows and `models.tsv` together.

`quick_ids.txt` is a fixed list. Add to it only on purpose, and then also rerun the shipped files
on `quick`.
