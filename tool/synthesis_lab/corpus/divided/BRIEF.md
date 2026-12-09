# Divided Recordings: Extra Test Sessions (One Recording That Speaks about Two or Three Matters)

Read `../SPEC.md` sections 2 to 6 and `../speakers.json` first; every rule there holds here unless
this file says otherwise. These sessions are kept apart from the main corpus (this folder) because
the app cannot yet divide a recording; they exist to measure whether the model can find the place
where a recording moves from one matter to another. All text is invented.

## What a session here looks like

- Group `divided`, ids `div-NNN` in the range your brief gives. 3 to 5 thoughts, one sitting.
- **One thought per session (two in about a third of the sessions) is a single voice recording of
  60 to 160 words in which the speaker talks about TWO different matters at length** (three matters
  in about a quarter of the sessions). Each matter gets at least two sentences and at least 25
  words. The speaker moves on the way people do: sometimes with a marker (`Anyway`, `Oh and`,
  `Other thing`, `Totally different`), often with no marker at all, and in about one session in six
  comes back to the first matter at the end (A, B, A).
- Such a thought carries `parts`: a list of `{"text", "note", "folder"}`. Each part is a run of
  whole sentences; the parts joined by ONE space are exactly the thought's `text`, character for
  character. `note` is the grouping label of that part, `folder` its accepted folders. The
  thought's own `note` is the label of its first part, `also` lists the other labels, and its
  `folder` is the first part's.
- The other thoughts are ordinary single-matter thoughts. Some of them belong to the same matters
  as the parts (same label), so that a part has a note to join; at least one matter of the session
  appears ONLY inside the divided thought.
- Two different matters are different in the sense of SPEC section 5: another task, event, problem
  or plan, also when both are in the same folder or involve the same person. Use both cases: about
  half of the divided thoughts hold two matters of the SAME folder, half of different folders.

## Traps (thoughts that must NOT be divided; they have no `parts`)

Each file contains at least four of each:
- a long single-matter thought (60 to 120 words) that touches something else only in passing, in
  half a sentence (`which reminds me the car needs its MOT but anyway`), and returns to its matter;
- a thought that lists several small errands or items in one breath (`pick up the dry cleaning,
  call mum back, and book the car in`): a list stays one thought;
- a long story or reflection about one matter with several sub-points.

## Facts

As SPEC section 6. A fact of a divided thought also carries `"part": k` (0-based index into
`parts`), because the fact must reach the note of that part.

## Before you finish

Run a check of your own file: it loads as JSON (a list of sessions); every `parts` list joined by
one space equals the thought's text exactly; every part has at least two sentences; labels in
`note`/`also`/`parts` agree; ids are unique and in range; at least one spelling of every fact
occurs in its thought (and in its part when `part` is given).
