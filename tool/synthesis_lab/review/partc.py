"""Part C of the first review: decisions that needed numbers. Figures are from TASK-140's Progress Log."""

PART_C = [
    {
        "id": "c-levels",
        "title": "Folders inside folders (two levels)",
        "body": [
            "You asked whether Work could hold a folder per project, two levels at most, and whether the model could cope. I tested it with three invented people whose lists have 7, 16 and 25 folders in two levels, 40 thoughts each.",
            "The model copes. A long two-level list is filed as well as the four standard folders, and the top level is right more often, because project folders carry specific descriptions. The cost is time: every folder adds a line the model reads on each run (25 folders: about 25 seconds more per run on your phone).",
            "What it needs is app work, not model work: the screens that create, rename, list and choose folders would have to show a parent and its children. I have not sized that work yet.",
        ],
        "table": {
            "head": ["Folder list", "Folders", "Exactly right", "Right top level"],
            "rows": [
                ["The four standard folders", "4", "85%", "85%"],
                ["Own folders, one level", "4 to 9", "78%", "78%"],
                ["Own folders, two levels", "7, 16 and 25", "82.5%", "93%"],
            ],
        },
        "options": [
            {"key": "later", "label": "After launch", "detail": " One level now. Two levels in the first update. This is what I recommend: the model is ready, the screens are not, and launch stays small."},
            {"key": "now", "label": "Build it for launch", "detail": " I size the screen work first and tell you what it adds."},
            {"key": "never", "label": "Not needed", "detail": " One level is enough."},
        ],
    },
    {
        "id": "c-about",
        "title": "One line about what you do",
        "body": [
            "With the four standard folders the model puts a thought in the right folder only about 65% of the time today. The main reason: it cannot know what work means for the person. For an invented caterer it filed the weddings and funerals he caters under Personal (31% right for him). The Work description in the app is written around software work.",
            "Tested: one optional line from the user about their work, for example \"I run a small catering business\", written into the Work folder's description. The caterer went from 35% to 100%. A builder with vague folder descriptions of his own went from 51% to 89%. Across the eight people on the standard list the result rose to 82%, but two got worse (a teacher who organises neighbourhood events: 73% to 59%), so the wording still needs work.",
            "Two more things help and need no question: choosing the folder once per note instead of once per thought, and showing the model two of your existing notes per folder as examples. I will build those in either way. Honest outlook: 85 to 90% on the standard list looks reachable; the 95% I set as a target does not.",
        ],
        "table": {
            "head": ["Standard four folders, 8 invented people", "Right folder"],
            "rows": [
                ["Today (per thought)", "65%"],
                ["Per note", "68%"],
                ["Per note, two existing notes per folder shown", "75%"],
                ["Per note, the person's line in the Work description", "82%"],
            ],
        },
        "options": [
            {"key": "ask", "label": "Yes, ask one optional line", "detail": " In the introduction and in Settings. It never leaves the phone. Recommended."},
            {"key": "noask", "label": "No extra question", "detail": " Improve the descriptions and use existing notes as examples only."},
        ],
    },
    {
        "id": "c-small",
        "title": "The smaller model cannot separate subjects",
        "body": [
            "To give every subject its own note, the model is asked for each thought: is this about the same matter as that note, or another? The large model (Qwen3 4B, the one on your phone) answers this correctly about 87% of the time, and mixed notes fall from 32% to 8% of all notes (confirmed with the app's own engine on 64 sessions: 36% to 9%). Asking it to pick from a list of notes, by letter or by name, failed in six different forms: it follows the form of the question, not the content.",
            "The small model (Qwen3 1.7B, offered on phones with 6 GB) cannot do it. With every wording I tried it answers \"same\" 99% of the time. On those phones notes would stay as they are today: one note per folder and time window.",
        ],
        "table": {
            "head": ["Grouping, 174 sessions", "Today", "Subject notes (large model)"],
            "rows": [
                ["Thoughts that belong together end up together", "83%", "78%"],
                ["Thoughts that belong apart end up apart", "56%", "93%"],
                ["Notes that mix subjects", "32%", "8%"],
            ],
        },
        "options": [
            {"key": "accept", "label": "Accept the difference", "detail": " The small model keeps today's grouping and its description says so. Recommended."},
            {"key": "drop", "label": "Do not offer the small model", "detail": " Until it can do the same. Fewer phones can use the app."},
        ],
    },
    {
        "id": "c-speed",
        "title": "Speed: remember the instructions between runs",
        "body": [
            "Before the model looks at a single thought, it reads its fixed instructions again on every run: about 40 seconds for each instruction text on your phone with the screen off. Today there are two texts (filing, writing). Subject notes add a third, and each thought then costs about 15 seconds of \"same matter?\" questions where filing costs about 8 seconds today. In real use, where thoughts arrive a few at a time, a run today takes about four minutes with the screen off (estimated from the measured token counts of 174 sessions), and well over a minute of that is re-reading instructions. Measured since (the app's own engine on the Mac, converted with your phone's speeds): with subject notes and the new writing a thought takes about 88 seconds instead of 51 when everything is processed in one go (174 sessions), about 70% more, and more still when very many notes are open at once. In real use I estimate about a third more per thought. Not yet measured on the phone itself.",
            "The reading of the fixed instructions can be saved to a file once and loaded in well under a second on later runs. That would save about two and a half minutes per run with the screen off, more than the new questions cost in a run of up to four new thoughts, so most runs would end up faster than today. The price: about 300 MB of storage with the large model (measured on the Mac: 50 to 115 MB for each of four instruction texts; if Android clears it, it is rebuilt on the next run), an engine change that needs careful testing on the phone, and a small change to our own rule that nothing of the model's state outlives a run. Only the fixed instructions would be saved, never anything you said.",
        ],
        "options": [
            {"key": "try", "label": "Yes, build and measure it", "detail": " After the quality changes are in. If the phone numbers disappoint, it comes out again. Recommended."},
            {"key": "no", "label": "Not now", "detail": " Accept that runs get slower, or I cut the cost elsewhere."},
        ],
    },
]
