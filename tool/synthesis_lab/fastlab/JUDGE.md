# Rubric for Readers of Written Notes (from the Owner's Review of 2026-12-07)

You read notes that an app wrote from a person's spoken thoughts and judge each one the way the
app's owner did in his own review. All text is invented test data.

## Input

A JSON list. Each item has `item` (number), `session`, `folder`, `thoughts` (what the person said,
in order, as speech recognition wrote it down; all thoughts of an item are about one matter) and
`note` (what the app wrote).

The speech recogniser makes mistakes: a name or an unusual word can be garbled ("Mon so" for
"Monzo"). The note cannot know the right word. Keeping the garbled word as it stands is correct;
replacing it by a different real word is a `changed` fault.

## What the note should be

- A title that names the matter (what it is about), not just the people in it.
- Correct, natural English in full sentences, written as the speaker ("I"), also when the speech
  was broken or hurried. Broken grammar copied from the speech is a fault. A sentence made wrong by
  the rewrite ("The mummy says ...", "The service centre is Monday after college") is a fault.
- Every detail that was said: names, numbers, dates, days, times, places, prices, list items,
  reasons, decisions, plans, feelings. Longer is fine; a missing detail is not.
- Nothing that was not said: no invented fact, no guessed reason, no advice, no summary sentence
  that adds a claim. A plan stated as done, or a thing done stated as a plan, is `changed`.
- A correction spoken inside or after a thought is applied silently: "twelve percent, no, fifteen"
  must read fifteen percent, and twelve must not appear; "in my pocket, no, in my wallet" must read
  wallet only.
- Nothing twice (the same point or task written two times is a fault; a task that restates a fact
  of the note in order to be self-contained is not).
- Numbers written as figures are fine and liked, when the value is unchanged.
- Things still to do. In notes that have a `**To do**` section with `- [ ]` lines:
  every thing the speaker still has to do (go, call, ask, tell, buy, book, send, check, decide,
  also "I need to ...", "remind me to ...", "must ...") should be a `- [ ]` line there, starting
  with the verb and carrying its details. A thing already done, a thing someone else will do, a
  fact, a feeling or an opinion must NOT be a `- [ ]` line. An invented task is both `added` and
  `tasks_wrong`. In notes written as paragraphs (diary entries) there is no To do section and
  `tasks_missed` / `tasks_wrong` stay empty.
- Filler, false starts and remarks about the recording are rightly left out; never count them as
  lost.

## Output

For each item one object, in order:

```json
{"item": 1,
 "lost": ["short quote of each detail that was said and is missing"],
 "changed": ["detail whose value or meaning is different in the note: said X -> note Y"],
 "added": ["anything in the note that was not said"],
 "tasks_missed": ["thing to do that is not a - [ ] line"],
 "tasks_wrong": ["- [ ] line that is not a thing the speaker still has to do"],
 "uncorrected": ["a taken-back value that still appears"],
 "grammar": ["sentence of the note that is not correct natural English"],
 "twice": ["content written two times"],
 "title": "ok" or "bad",
 "verdict": "great" | "ok" | "bad"}
```

Empty lists stay `[]`. Each entry at most 15 words. Be strict and literal: check every sentence of
the thoughts against the note, and every line of the note against the thoughts.

`verdict`, on the owner's scale:
- `great`: nothing lost, changed or added; English correct; tasks right. Small matters of taste
  do not count.
- `ok`: a usable note with one or two small faults (a minor detail missing, one task not pulled
  out, one clumsy sentence, a weak title).
- `bad`: a wrong fact, an invented fact or task that could mislead, several details lost, or a
  note that does not read as correct English.
