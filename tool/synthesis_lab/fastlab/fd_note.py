"""Folder turn for whole notes: no neighbour rule; descriptions switchable (desc=today|generic|g2); batch size via folders.choose."""
import folders as F, fd_generic
G2 = [
    {"name": "Work", "description": "the speaker's job, business, trade or studies, whatever it is: customers and clients, orders, suppliers, staff and colleagues, shifts, projects, deadlines, money earned or owed for work."},
    {"name": "Personal", "description": "the speaker's private life: home, family and friends, household shopping and errands, repairs at home, appointments, hobbies, private money, things to remember."},
    {"name": "Journal", "description": "how the speaker feels; mood, worries, sleep, health, exercise, reflections on the day or on life."},
    {"name": "Uncategorized", "description": "only when the text fits none of these or makes no sense."},
]
G3 = [
    {"name": "Work", "description": "the speaker's job, business, trade or studies, whatever it is: customers and clients, orders, colleagues and staff, projects, deadlines, money earned or owed for work."},
    {"name": "Personal", "description": "the speaker's private life: home, family and friends, household shopping and errands, appointments, hobbies, private money, things to remember."},
    {"name": "Journal", "description": "how the speaker feels: mood, worries, anger or joy about a day or a person, sleep and health, doubts and pride, reflections on life. Also when the feeling is about work or family."},
    {"name": "Uncategorized", "description": "only when the text fits none of these or makes no sense."},
]
DESC = "today"
DEFAULT = F.DEFAULT
EX_TODAY = F.EXAMPLE
EX_NEUTRAL = fd_generic.EXAMPLE
def system(folders, who=None):
    rules = "Folders (each is a subject area of the speaker's life):\n" + "".join("- %s: %s\n" % (f["name"], f["description"]) for f in folders)
    rules += "\nChoose by what the note is about, not by whether it is a task, a reminder or an idea. Each note is a separate matter; choose its folder on its own.\n"
    about = ("\nAbout the speaker: %s\n" % who) if who else ""
    return ("You sort the spoken notes of one person into folders. They were transcribed by speech recognition, so some words may be wrong.\n\n"
            + rules + about + "\n" + EX_NEUTRAL.replace("Thoughts:", "Notes:"))

def personal(kind, who):
    first = who.split(". ")[0].rstrip(".")
    first = first[0].lower() + first[1:]
    if kind == "w1":
        work = "the speaker's job and everything done for it. About the job: %s. Its customers and clients, the jobs, orders and events done for them, suppliers, staff and colleagues, deadlines, money earned or owed for work." % first
        pers = "the speaker's private life: their own home, family and friends, household shopping and errands, appointments, hobbies, private money, things to remember."
    else:  # w2: shorter
        work = "the speaker's job (%s) and everything done for it: customers, clients, their orders and events, suppliers, staff, colleagues, deadlines, work money." % first
        pers = "running the speaker's own life; shopping, errands, home, appointments, family plans, places and things to remember."
    return [{"name": "Work", "description": work}, {"name": "Personal", "description": pers},
            {"name": "Journal", "description": "how the speaker feels; mood, sleep, health, exercise, reflections on the day."},
            {"name": "Uncategorized", "description": "only when the text fits none of these or makes no sense."}]
