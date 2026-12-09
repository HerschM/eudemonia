"""Part B of the first review: hand-written target notes to choose between.

Each entry names a corpus session of the tuning set. `today` is filled in by build.py from the
baseline run. The other options are written by hand from the same transcript, with the
transcript's own spellings (a note can only keep what it was given).
"""

PART_B = [
    {
        "id": "b-shape",
        "session": "evd-011",
        "title": "What a note should look like",
        "question": "A caterer records five thoughts about two work matters: a wedding and his van. Which result do you want?",
        "options": [
            {"key": "today", "label": "Today", "blurb": "What the app writes now."},
            {
                "key": "points",
                "label": "Two notes, tidy points",
                "blurb": "One note per matter. Each point is rewritten as a clean sentence; nothing is pulled apart.",
                "notes": [
                    {"folder": "Work", "text": """**Ajay wedding, Saturday the 14th**

- 120 guests, in Altringham. My quote was £6,200.
- Menu: Jolliff, grilled chicken and cal. The mother wants wakai at the late table.
- I need four extra hands. EC and Marlon have said yes; ask Gift's cousin, the one who did the Salford Keys job.
- Order 10 kilos of Plantin from the Cheatham Hill people on Thursday, for delivery on Friday."""},
                    {"folder": "Work", "text": """**Van making a noise when braking**

- Booked in at Danny's garage on Thursday at 8 o'clock.
- If it is the pads, fine. If it is the discs, it will not be easy.
- If the van is off the road past Friday, I will borrow Quisy's. Ask him tonight."""},
                ],
            },
            {
                "key": "todo",
                "label": "Two notes, with a checklist",
                "blurb": "One note per matter, a summary line on top, and the things still to do pulled out as boxes you can tick.",
                "notes": [
                    {"folder": "Work", "text": """**Ajay wedding, Saturday the 14th**

120 guests in Altringham. My quote was £6,200.

- Menu: Jolliff, grilled chicken and cal. The mother wants wakai at the late table.
- Four extra hands needed. EC and Marlon have said yes.

**To do**
- [ ] Ask Gift's cousin, the one who did the Salford Keys job.
- [ ] Thursday: order 10 kilos of Plantin from the Cheatham Hill people, for Friday delivery."""},
                    {"folder": "Work", "text": """**Van making a noise when braking**

Booked in at Danny's garage on Thursday at 8 o'clock. Pads would be fine; discs would not be easy.

**To do**
- [ ] Ask Quisy tonight whether I can borrow his van if mine is off the road past Friday."""},
                ],
            },
        ],
    },
    {
        "id": "b-journal",
        "session": "fee-014",
        "title": "Journal notes: points or paragraphs",
        "question": "A student records two reflections in the evening. Both belong in Journal. Which result do you want?",
        "options": [
            {"key": "today", "label": "Today", "blurb": "What the app writes now."},
            {
                "key": "points",
                "label": "Two notes, as points",
                "blurb": "One note per reflection, written as short points.",
                "notes": [
                    {"folder": "Journal", "text": """**Chuseok away from home**

- It is Chuseok today and nobody here knows.
- At home my mother and my aunt are making songpyeon, and my brother is complaining about the sesame filling. I ate instant ramyeon at my desk.
- This is the third year I have missed it. My grandmother is 86 and I may have only a few more Chuseok with her.
- I did not even call halmoni. I meant to call after preparing the tutorial, and now it is nearly five in the morning there, so Chuseok is already over."""},
                    {"folder": "Journal", "text": """**Sharp with Oskar in the tutorial**

- Oskar asked the same Hardy-Weinberg question for the third time and I said "we did this already" in front of everybody. His face went red.
- He is only eighteen and very nervous. In my first year here I was too afraid to ask anything.
- I feel terrible about it."""},
                ],
            },
            {
                "key": "prose",
                "label": "Two notes, as paragraphs",
                "blurb": "One note per reflection, written as a diary entry in her own voice.",
                "notes": [
                    {"folder": "Journal", "text": """**Chuseok away from home**

It is Chuseok today and nobody here knows. At home my mother and my aunt are making songpyeon at the table, and my brother is complaining about the sesame filling. I ate instant ramyeon at my desk. This is the third year I have missed it. My grandmother is 86 now, and I think I may have only a few more Chuseok with her.

I did not even call halmoni. I told myself I would call after preparing the tutorial, and now it is nearly five in the morning there, so Chuseok is already over."""},
                    {"folder": "Journal", "text": """**Sharp with Oskar in the tutorial**

In the tutorial today I was sharp with Oskar. He asked the same Hardy-Weinberg question for the third time and I said "we did this already" in front of everybody. His face went red. He is only eighteen and very nervous, and in my own first year here I was too afraid to ask anything. I feel terrible about it."""},
                ],
            },
        ],
    },
    {
        "id": "b-errands",
        "session": "evd-007",
        "title": "Small errands: together or apart",
        "question": "A mother records one real matter (a meal rota for neighbours with a new baby) and two small errands for her children. Where should the errands go?",
        "options": [
            {
                "key": "apart",
                "label": "Each errand its own note",
                "blurb": "Three notes. Every title names exactly one thing.",
                "notes": [
                    {"folder": "Personal", "text": """**Meal train for the Brennans**

- Starts on the 5th. Monday, Wednesday and Friday are filled for the first two weeks.
- Linda has Monday and the paddles have Wednesday. I take the first Friday, the 9th: chicken and rice casserole and a salad.
- No dairy, for the baby. Linda's lasagna has cheese: tell her, maybe she can do the pasta bake with just red sauce.
- Put a cooler on the Brennans' porch with a note, so nobody rings the bell while the baby is sleeping."""},
                    {"folder": "Personal", "text": """**Caleb's soccer pictures**

- Saturday at 8.45, not 9 as the first email said.
- He needs the clean white socks, not the gray ones."""},
                    {"folder": "Personal", "text": """**Present for Sophie's party**

- Ruby needs a present for Sophie's party on the 17th, under $15. Maybe the sticker book set from Target."""},
                ],
            },
            {
                "key": "together",
                "label": "Errands share one note",
                "blurb": "Two notes. Fewer notes in the list, but the errand note's title has to cover two things.",
                "notes": [
                    {"folder": "Personal", "text": """**Meal train for the Brennans**

- Starts on the 5th. Monday, Wednesday and Friday are filled for the first two weeks.
- Linda has Monday and the paddles have Wednesday. I take the first Friday, the 9th: chicken and rice casserole and a salad.
- No dairy, for the baby. Linda's lasagna has cheese: tell her, maybe she can do the pasta bake with just red sauce.
- Put a cooler on the Brennans' porch with a note, so nobody rings the bell while the baby is sleeping."""},
                    {"folder": "Personal", "text": """**Kids: soccer pictures and a party present**

- Caleb's soccer pictures are Saturday at 8.45, not 9 as the first email said. He needs the clean white socks, not the gray ones.
- Ruby needs a present for Sophie's party on the 17th, under $15. Maybe the sticker book set from Target."""},
                ],
            },
        ],
    },
    {
        "id": "b-split",
        "session": "grp-004",
        "title": "One recording about two things",
        "question": "A founder's third recording talks about a colleague working from Lisbon and then, in the same breath, about pricing. Should that one recording be divided between two notes?",
        "options": [
            {
                "key": "whole",
                "label": "The recording stays whole",
                "blurb": "Every recording lands on one note. The pricing part of recording 3 stays on the Lisbon note under its own heading. Simple and safe; this is what I plan unless you choose otherwise.",
                "notes": [
                    {"folder": "Work", "text": """**Jo working from Lisbon in January**

- Jo asked to work from Lisbon for all of January; her sister is having a baby there. I said probably, and I think I will just say yes: she has earned it after the summer we had.
- She would be six hours ahead. We do user interviews on Tuesday afternoons, so she would take those in her evening, which she says is fine.
- Her contractor agreement needs updating before she goes; where she works from matters legally, I think. Check with Hal at the law firm before the holidays.

**Annual plan**
- At 200 a year it works out to about 17 a month and nobody blinks, but then the monthly looks silly next to it. Maybe I kill the monthly at launch. That feels brave; I would want to test it on the waitlist first."""},
                    {"folder": "Work", "text": """**Premium tier pricing**

- 19.99 or 29. If the coaching calls are in it, 29 makes sense; if it is just the plans, 19.99 is already pushing it.
- The waitlist test needs at least 500 emails to learn anything and we have 380. Maybe push it in the newsletter on Thursday."""},
                    {"folder": "Journal", "text": """**Knee**

- It felt weird again at mile 9 tonight: not pain exactly, more a tightness on the outside. It is 12 weeks to the half and I do not want to lose a month to this.
- Ice it tonight for 20 minutes and skip Thursday's tempo run. Maybe an easy five on the treadmill to see how it feels."""},
                ],
            },
            {
                "key": "divided",
                "label": "The recording is divided",
                "blurb": "The pricing part of recording 3 moves to the pricing note. Cleaner notes, but one recording then belongs to two notes: a deeper change (delete, edit and move-out of a thought, and the stored data) with more that can go wrong.",
                "notes": [
                    {"folder": "Work", "text": """**Jo working from Lisbon in January**

- Jo asked to work from Lisbon for all of January; her sister is having a baby there. I said probably, and I think I will just say yes: she has earned it after the summer we had.
- She would be six hours ahead. We do user interviews on Tuesday afternoons, so she would take those in her evening, which she says is fine.
- Her contractor agreement needs updating before she goes; where she works from matters legally, I think. Check with Hal at the law firm before the holidays."""},
                    {"folder": "Work", "text": """**Premium tier and annual plan pricing**

- Premium tier: 19.99 or 29. If the coaching calls are in it, 29 makes sense; if it is just the plans, 19.99 is already pushing it.
- Annual plan: at 200 a year it works out to about 17 a month and nobody blinks, but then the monthly looks silly next to it. Maybe I kill the monthly at launch. That feels brave; I would want to test it on the waitlist first.
- The waitlist test needs at least 500 emails to learn anything and we have 380. Maybe push it in the newsletter on Thursday."""},
                    {"folder": "Journal", "text": """**Knee**

- It felt weird again at mile 9 tonight: not pain exactly, more a tightness on the outside. It is 12 weeks to the half and I do not want to lose a month to this.
- Ice it tonight for 20 minutes and skip Thursday's tempo run. Maybe an easy five on the treadmill to see how it feels."""},
                ],
            },
        ],
    },
    {
        "id": "b-oneline",
        "session": "typ-002",
        "title": "A single short line",
        "question": "Someone types one short line and nothing else. What should become of it?",
        "options": [
            {"key": "today", "label": "Today", "blurb": "What the app writes now. The model is run for it."},
            {
                "key": "assaid",
                "label": "Kept exactly as written",
                "blurb": "The line is the note. Nothing is rewritten, nothing can be lost, and it costs no model time.",
                "notes": [{"folder": "Personal", "text": "ring dentist tmrw re the filling, recpetion shuts at 5 - 020 7946 0871"}],
            },
            {
                "key": "clean",
                "label": "One clean line with a title",
                "blurb": "The model tidies it and gives it a title, without headings.",
                "notes": [{"folder": "Personal", "text": """**Ring the dentist tomorrow**

- About the filling. Reception shuts at 5. 020 7946 0871"""}],
            },
        ],
    },
    {
        "id": "b-english",
        "session": "brk-002",
        "only_thoughts": [1, 2, 4],
        "title": "How much to correct the English",
        "question": "A nurse, tired after a night shift, records in hurried English. How far should the note correct it?",
        "options": [
            {
                "key": "light",
                "label": "Lightly: her phrases stay",
                "blurb": "Only what is broken is mended. It still sounds like her.",
                "notes": [{"folder": "Personal", "text": """**Anika's fever**

- Anika had fever in the night. Karthik messaged at 2 am: 99.5.
- If it goes above 100, give crossing syrup, 5 ml, not before. Ask Karthik whether he gave it already.
- She is very weak, not even drinking milk. Message Sheela madam: Anika is not coming to play school today. Tomorrow I will see.
- Sunday, if the fever is still there: take her to Dr Prakash, 10:30 at the clinic. He will do the blood test."""}],
            },
            {
                "key": "full",
                "label": "Fully: standard English",
                "blurb": "Every sentence is rewritten into correct, neutral English.",
                "notes": [{"folder": "Personal", "text": """**Anika's fever**

- Anika had a fever during the night. Karthik messaged at 2 am to say it was 99.5.
- If it goes above 100, give her the crossing syrup, 5 ml, and not before that. Ask Karthik whether he has already given it.
- She is very weak and is not even drinking milk. Message Sheela madam that Anika will not come to play school today; I will decide about tomorrow when it comes.
- If she still has the fever on Sunday, take her to Dr Prakash at 10:30 at the clinic, where he will do the blood test."""}],
            },
        ],
    },
]
