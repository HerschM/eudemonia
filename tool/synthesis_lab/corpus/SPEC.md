# Synthesis Lab Corpus: Input Specification (Invented Thoughts, Marked Folders, Grouping and Key Facts)

This folder holds the test inputs for the note-quality experiment (`TASKS.md` TASK-140). Every
text here is invented. Nothing comes from a real user, and nothing from the user's own recordings
may ever be copied here.

A **thought** is one voice recording (as the phone's speech recogniser wrote it down) or one note
typed by hand. The app later files each thought into a folder and writes one note from the
thoughts that belong together. The corpus says, for each invented session, what the right
filing and grouping is and which details the written note must keep.

## 1. Files

- `speakers.json`: the invented people and their folder lists. Do not edit it when writing sessions.
- `sessions/<name>.json`: one JSON array of sessions per file.
- `split.json`: made by a script; says which sessions are held back for the final validation.

## 2. Speakers

Each session belongs to one speaker from `speakers.json`. Read the speaker's `who` line and
folder list before writing: the thoughts must sound like that person and the folder labels must
use that person's folder names exactly. `"folders": "default"` means the app's four standard
folders:

- `Work`: the job and the app or software being built; colleagues, clients, meetings, budgets, invoices, design, features, product plans, work travel.
- `Personal`: running the speaker's own life; shopping, errands, home, appointments, family plans, places and things to remember.
- `Journal`: how the speaker feels; mood, sleep, health, exercise, reflections on the day.
- `Uncategorized`: only when the text fits none of these or makes no sense.

Some speakers have two levels, written `Parent / Child` (for example `Work / Atlas app`). The
parent is also a folder of its own, for thoughts that fit none of its children.

## 3. Session Format

```json
{
  "id": "grp-003",
  "group": "grouping",
  "speaker": "maya",
  "start": "2026-10-13T18:05:00",
  "about": "Two separate reflections, both Journal, with a shopping reminder between them, then an afterthought to the first.",
  "watch": "The worry about Tom and the doubt about the job must not land on one note. Thought 4 belongs with thought 1.",
  "thoughts": [
    {"n": 1, "at": 0,   "kind": "voice", "text": "...", "folder": ["Journal"],  "note": "A"},
    {"n": 2, "at": 75,  "kind": "voice", "text": "...", "folder": ["Personal"], "note": "B"},
    {"n": 3, "at": 190, "kind": "voice", "text": "...", "folder": ["Journal"],  "note": "C"},
    {"n": 4, "at": 265, "kind": "voice", "text": "...", "folder": ["Journal"],  "note": "A"}
  ],
  "facts": [
    {"n": 1, "any": ["Tom"]},
    {"n": 2, "any": ["oat milk"]},
    {"n": 3, "any": ["two years", "2 years"]}
  ],
  "never": []
}
```

| Field | Rule |
|---|---|
| `id` | The prefix and number range given in your brief, three digits (`evd-001`). Unique. |
| `group` | The group name given in your brief. |
| `speaker` | A key of `speakers.json`. |
| `start` | Local date and time of the first thought, between 2026-09-01 and 2026-11-30, at a believable hour. |
| `about` | One line: what happens in the session and what it tests. |
| `watch` | One or two sentences: what a careless note would get wrong here. Required. |
| `thoughts[].n` | 1, 2, 3 ... in time order. |
| `thoughts[].at` | Whole seconds after `start`, strictly rising. Speech runs at about 2.5 words a second, so a thought of 50 words takes 20 seconds; the next thought cannot start before the previous one has ended. |
| `thoughts[].kind` | `voice` or `typed`. |
| `thoughts[].text` | The thought, as the app would hold it (Section 4). |
| `thoughts[].folder` | The folders that are acceptable for this thought, best first. Names exactly as in the speaker's list. |
| `thoughts[].note` | The grouping label (Section 5). |
| `thoughts[].also` | Optional list of other labels, only for one thought that really covers two subjects at length. |
| `facts` | The details the note must keep (Section 6). |
| `never` | Optional. Words or short phrases that must not appear in any note of this session (Section 6). |

Unless your brief says otherwise, keep a session inside one sitting: no gap between two thoughts
longer than 45 minutes and less than 2 hours from the first thought to the last.

## 4. How a Thought Reads

### Voice thoughts

Write what a speech recogniser would produce from a person talking to their phone, not what a
writer would compose.

- Sentence case with the commas, full stops and question marks a recogniser adds. Names are capitalised. No line breaks, no quotation marks, no emoji, no lists with dashes.
- Numbers: write them the way the person says them (`nine thirty`, `seven pm`, `forty two thousand pounds`, `the 23rd of October`). Most voice thoughts are later spoken by a computer voice and transcribed by the app's own speech model (`tool/synthesis_lab/speak.py`), which then replaces your text; your wording is kept in `said`. That model (measured 2026-12-04) writes times, dates and amounts mostly as digits with their symbols (`9.30` or `10:45`, `7pm`, `£42,000`, `$250`, `23rd October`, `960mm`, `18,500 rupees`), keeps small counts as words (`two pieces`, `the fifth`), sometimes glues a symbol to the word before it (`for$250`) and misspells unusual names (`Dwinkowalski` for Dwayne Kowalski, `Okefor` for Okafor, `flat for B` for flat 4B). In the groups that are not spoken afterwards (`broken_language`, `long`, `stress`) write the numbers the way that model does.
- People do not speak in finished prose. Sentences start with `So`, `Okay`, `And`, `Also`, `Oh`. They trail off. They say `kind of`, `basically`, `I think`. Use this lightly everywhere and heavily where your group asks for it.
- Nobody addresses the app. A thought is a note to oneself: a reminder, an idea, something that happened, a worry, a plan, a list, a decision, a question to oneself.
- Lengths: most thoughts are 6 to 30 words. About a third are 30 to 90 words. A few are longer. Do not make every thought the same length or the same shape, and do not start every reminder with `I need to` or `Remind me to`.
- Vary the content: names from many cultures, different cities and currencies, different jobs and family set-ups, as each speaker's `who` line suggests.

Too polished (do not write this):

> I need to schedule a meeting with the design team for Thursday at 3 PM to review the updated onboarding flow and finalize the color palette.

Believable:

> Okay, so Thursday at three, I want the design people in a room, we go through the new onboarding and, yeah, the colours need to be final by then, no more back and forth.

### Typed thoughts

Typed on a phone in a hurry: lowercase starts, missing full stops, abbreviations (`tmrw`, `w/`,
`appt`), a typo here and there, line breaks (`\n`) for lists, dashes for list items, sometimes a
link, an email address, a phone number, a pasted address or an emoji.

### Things to avoid in every group

- Anything taken from a real person's private life or from this project's own recordings.
- The scenes used as worked examples inside the app's prompts: emailing Daniel a contract before Friday; a flat on Park Street for eighteen hundred a month; asking Dev to move the release to Monday; buying stamps and posting a letter; a login button that should be bigger.
- Text that only makes sense as a test. Each session should be something a person could really have said.

## 5. Grouping Labels (`note`)

The label says which thoughts belong on one note. Ask: would a careful person keep these on the
same page of a notebook?

- **Same label (`A` and `A`)**: must be on one note. The same project, event, person, problem, decision or list. A thought that continues, corrects or adds to an earlier one (`also the blue one`, `actually make it vanilla`) carries the label of the thought it belongs to.
- **Different letters (`A` and `B`)**: must be on different notes, also when both go into the same folder. A reflection on a relationship and a reflection on the job are both `Journal` and still two notes. The app's onboarding and a client's invoice are both `Work` and still two notes.
- **Same letter, different digit (`A1` and `A2`)**: either way is fine. Use this for loose kin: a run of small unrelated errands, several short remarks about the same day. `A1` with `A1` must be together; `A1` with `A2` may be together or apart; `A1` with `B` must be apart.
- **`also`**: when one single thought covers a second subject at length (a two-minute ramble about a birthday and then about a job offer), give it the label of its first subject in `note` and the other label in `also`. Use it rarely.

Thoughts that carry the same label must lie in one sitting (no gap over 45 minutes between
neighbours with that label, less than 2 hours from its first to its last).

## 6. Key Facts (`facts`) and Forbidden Words (`never`)

`facts` lists the details whose loss would upset the speaker: names, numbers, amounts, dates,
times, places, quantities, decisions, the key word of a reason.

- Each fact names the thought that states it (`n`) and gives one or more spellings (`any`). The note passes when any one of them appears.
- For numbers and times always list the spoken form and the digit forms, because the speech model will turn the words into digits and a tidy note may use either: `["forty two thousand", "42,000", "42k"]`, `["nine thirty", "9:30", "half past nine"]`, `["seven pm", "7 pm", "19:00"]`, `["the 30th", "30th", "thirtieth"]`, `["two hundred and fifty dollars", "$250", "250 dollars"]`. Matching ignores capitals, punctuation and currency signs, treats `9:30` and `9.30` alike and `7pm` like `7 pm`.
- At least one spelling of each fact must occur in that thought's `text`, letter for letter apart from capitals and punctuation. When the text holds a mis-heard word, the fact uses the mis-heard spelling and may add the intended one: `["river port", "Riverpod"]`.
- When a detail is corrected (within a thought or by a later thought), the fact is the corrected value, attached to the thought that gives the correction.
- 4 to 10 facts for an ordinary session, more where the group asks for it. Spread them over the thoughts; do not pick only from the first one.

`never` is for the clear cases only: the value a speaker took back within the same thought
(`Tuesday, no, Wednesday`: `Tuesday`, provided no other thought mentions Tuesday), the answer
to a question the speaker only asked, the text of a message the speaker only said they wanted to
write. Leave it empty when in doubt.

## 7. Groups

| Group | Prefix | What its sessions hold |
|---|---|---|
| `everyday` | `evd` | Ordinary life and work with light speech habits. 3 to 7 thoughts; about one session in seven is a single thought. One to three subjects. In at least a third of the sessions two different subjects fall into the same folder. |
| `messy_speech` | `msy` | 2 to 6 thoughts with heavy speech habits: fillers (`um`, `uh`, `like`, `you know`, `I mean`, `so yeah`), false starts, sentences begun again, self-corrections, repeating the same point, trailing off, a remark about the recording itself (`is this on? okay`), run-on thoughts of 60 to 120 words. |
| `broken_language` | `brk` | 2 to 6 thoughts in the speaker's imperfect English or through a struggling recogniser: dropped articles, wrong tense or preposition, word order from another language, a word of the mother tongue spelled as the recogniser would guess it, mis-heard names and technical terms, missing or misplaced punctuation, a thought cut off mid-sentence. A careful reader must still be able to tell what was meant. |
| `typed` | `typ` | 2 to 6 thoughts, most of them `typed` (Section 4); some sessions mix typed and voice. |
| `facts` | `fct` | 2 to 5 thoughts dense with details: prices, quantities, measurements, dates, times, phone numbers, addresses, flight or order numbers, doses, several people with their roles, lists of 5 to 12 items, comparisons. 8 to 12 facts each. |
| `grouping` | `grp` | 4 to 9 thoughts on 2 to 4 subjects, interleaved. Your brief lists the patterns the file must contain. |
| `feelings` | `fee` | 1 to 4 thoughts of reflection, worry, venting, grief, anger, joy or shame, about relationships, work, family, health or oneself. Some are 120 to 250 words. A few use strong language. The speaker is not asking for advice. |
| `traps` | `trp` | 2 to 5 thoughts, at least one of them a trap. Your brief lists the kinds. |
| `long` | `lng` | One thought of 150 to 700 words (a story, a meeting recalled, a plan talked through, a description, something read aloud), alone or with one to three short thoughts around it. |
| `additions` | `add` | 6 to 12 thoughts arriving in two to four bursts. Between bursts a quiet gap of 2 to 30 minutes. Later bursts continue earlier subjects, correct an earlier detail and start a new subject. |
| `stress` | `str` | Very large sessions; the brief gives the size and the number of subjects. |

## 8. What the Linter Checks (`tool/synthesis_lab/lint.py`)

Valid JSON and field types; unique ids with the right prefix; the speaker exists; every folder
name is in the speaker's list; `n` runs 1, 2, 3; `at` rises and leaves room for the words
spoken; labels have the form letter or letter plus digit; thoughts with the same label lie in one
sitting; every fact names an existing thought and at least one spelling occurs in that thought's
text; `never` words do not occur in a way the facts require; no two thoughts in the corpus share
the same text; the forbidden example scenes are absent.
