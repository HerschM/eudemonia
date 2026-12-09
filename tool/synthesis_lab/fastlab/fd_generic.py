"""Standard folders described for any occupation; neutral example."""
DEFAULT = [
    {"name": "Work", "description": "the speaker's job, business, trade or studies, whatever it is: customers and clients, orders, suppliers, staff and colleagues, shifts, projects, deadlines, money earned or owed for work."},
    {"name": "Personal", "description": "the speaker's private life: home, family and friends, household shopping and errands, appointments, hobbies, private money, things to remember."},
    {"name": "Journal", "description": "how the speaker feels and is: mood, worries, grief, doubts, sleep, health, exercise, reflections on the day or on life. Choose it whenever the thought is mainly about a feeling, whatever the feeling is about."},
    {"name": "Uncategorized", "description": "only when the text fits none of these or makes no sense."},
]
EXAMPLE = ("Example:\nThoughts:\n1. Ask Dana to cover my shift on Friday.\n2. Buy stamps and post the letter.\n"
           "3. Also the Hughes order has to go out on Monday.\n4. Slept badly, feeling low today.\nAnswer:\n1: Work\n2: Personal\n3: Work\n4: Journal")
WHO = None
def system(folders, who=None):
    rules = "Folders (each is a subject area of the speaker's life):\n" + "".join("- %s: %s\n" % (f["name"], f["description"]) for f in folders)
    rules += "\nChoose by what the thought is about, not by whether it is a task, a reminder or an idea.\n"
    about = ("\nAbout the speaker: %s\n" % who) if who else ""
    return ("You sort the spoken thoughts of one person into folders. The thoughts were transcribed by speech recognition, so some words may be wrong.\n\n"
            + rules + about + "\nA short or unclear thought usually continues the subject of the thoughts next to it.\n\n" + EXAMPLE)
