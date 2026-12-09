"""Folder turn of the app (today's organise prompt) for a list of item texts, and variants of the folder descriptions."""
from core import *
# The starter folders of the app. Neutral descriptions since 2026-12-10 (user decision 2026-12-09 `fold-start`; measured equal to
# the earlier ones, 69.9 % against 69.7 % of the gold notes of the standard list); the earlier list is DEFAULT_BEFORE_2026_12_10.
DEFAULT = [
    {"name": "Work", "description": "the speaker's job, business, trade or studies, whatever it is: customers and clients, orders, colleagues and staff, projects, deadlines, money earned or owed for work."},
    {"name": "Personal", "description": "the speaker's private life: home, family and friends, household shopping and errands, appointments, hobbies, private money, things to remember."},
    {"name": "Journal", "description": "how the speaker feels: mood, worries, anger or joy about a day or a person, sleep and health, doubts and pride, reflections on life. Also when the feeling is about work or family."},
    {"name": "Uncategorized", "description": "only when the text fits none of these or makes no sense."},
]
DEFAULT_BEFORE_2026_12_10 = [
    {"name": "Work", "description": "the job and the app or software being built; colleagues, clients, meetings, budgets, invoices, design, features, product plans, work travel."},
    {"name": "Personal", "description": "running the speaker's own life; shopping, errands, home, appointments, family plans, places and things to remember."},
    {"name": "Journal", "description": "how the speaker feels; mood, sleep, health, exercise, reflections on the day."},
    {"name": "Uncategorized", "description": "only when the text fits none of these or makes no sense."},
]
EXAMPLE = ("Example:\nThoughts:\n1. Ask Dev to move the release to Monday.\n2. Buy stamps and post the letter.\n"
           "3. Also the login button should be bigger.\n4. Slept badly, feeling low today.\nAnswer:\n1: Work\n2: Personal\n3: Work\n4: Journal")

def folder_list(speaker, speakers_, default=None):
    f = speakers_[speaker]["folders"]
    return (default or DEFAULT) if f == "default" else f

def system_today(folders):
    rules = "Folders (each is a subject area of the speaker's life):\n" + "".join("- %s: %s\n" % (f["name"], f["description"]) for f in folders)
    rules += "\nChoose by what the thought is about, not by whether it is a task, a reminder or an idea.\n"
    return ("You sort the spoken thoughts of one person into folders. The thoughts were transcribed by speech recognition, so some words may be wrong.\n\n"
            + rules + "\nA short or unclear thought usually continues the subject of the thoughts next to it.\n\n" + EXAMPLE)

def choose(items, folders, system=None, batch=5, word="Thoughts"):
    """items: texts. Returns one folder name per item."""
    system = system or system_today(folders)
    out = []
    for i in range(0, len(items), batch):
        part = items[i:i + batch]
        user = word + ":\n" + "\n".join("%d. %s" % (k + 1, x) for k, x in enumerate(part)) + "\nAnswer:"
        g = "root ::= " + " ".join('"%s%d: " folder' % ("" if k == 0 else "\\n", k + 1) for k in range(len(part))) + "\nfolder ::= " + " | ".join('"%s"' % esc(f["name"]) for f in folders) + "\n"
        raw = gen(wrap(system, user), grammar=g, n=8 * len(part) + 8)
        got = [l.split(": ", 1)[1].strip() if ": " in l else folders[-1]["name"] for l in raw.strip().split("\n")]
        out += (got + [folders[-1]["name"]] * len(part))[:len(part)]
    return out
