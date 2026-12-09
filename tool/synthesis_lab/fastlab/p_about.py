"""Variant: the model first writes what the new thought is about, then picks a note or New."""
from core import cut, esc
BUDGET = 32
GIG='- Gig on the 14th: The gig is on the 14th, the set list is nearly done and the van is booked.\n'
TOM='- Tomato plants: The tomatoes need staking before the weekend.\n'
DOU='- Doubts about my job: I keep wondering whether I am any good at my job.\n'
SYSTEM=("You keep the notes of one person in order. Each note is about one matter: one project, event, person, problem, plan or list, and has a short name. The person's thoughts were spoken and transcribed by speech recognition, so some words may be wrong.\n\n"
 'You are shown the notes so far and one new thought. Answer with two lines:\n'
 'About: the matter the new thought is about, in two to five words.\n'
 'Note: the name of the note about that same matter, exactly as written, or "New" when no note is about that matter.\n'
 'Different matters get different notes, also when they are of the same kind: two different worries are two notes, two different clients are two notes, two different errands are two notes. Only a thought that continues a note, adds a detail to it or corrects something in it goes to that note.\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+'New thought: Also ask Rhys if he can drive the van.\nAnswer:\nAbout: Driver for the gig van\nNote: Gig on the 14th\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+'New thought: I keep wondering whether I am any good at my job.\nAnswer:\nAbout: Doubts about my job\nNote: New\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+DOU+'New thought: Mum sounded tired on the phone, I should visit more often.\nAnswer:\nAbout: Visiting Mum\nNote: New\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+DOU+'New thought: And the beans, they need staking too.\nAnswer:\nAbout: Staking the beans\nNote: Tomato plants\n\n'
 'Example:\nNotes so far: none\nNew thought: Renew the car insurance, it runs out on the 30th.\nAnswer:\nAbout: Car insurance renewal\nNote: New')

def build(shown, t, prev, opts):
    seed = int(opts.get("seed", 20))
    def body(n):
        return cut(n["texts"][0], seed) if opts.get("body", "first") == "first" else cut(" ".join(n["texts"]), seed)
    lines = ["- %s: %s" % (n["name"], body(n)) for n in shown]
    user = ("Notes so far:\n" + "\n".join(lines) + "\n") if lines else "Notes so far: none\n"
    user += "New thought: %s\nAnswer:" % cut(t["text"], 150)
    fresh = 'fresh ::= [A-Za-z0-9] [^\\n]{1,47}\n'
    pick = '"New"' if not shown else "(" + " | ".join(['"New"'] + ['"%s"' % esc(n["name"]) for n in shown]) + ")"
    return user, 'root ::= "About: " fresh "\\nNote: " ' + pick + "\n" + fresh

def parse(reply_first_line, shown, notes):
    raise NotImplementedError

def parse2(raw, shown, notes):
    lines = [l.strip() for l in raw.split("\n") if l.strip()]
    about = lines[0][6:].strip() if lines and lines[0].startswith("About:") else "Note"
    pick = lines[1][5:].strip() if len(lines) > 1 and lines[1].startswith("Note:") else "New"
    for n in shown:
        if n["name"] == pick: return n
    rest = " ".join(about.rstrip(".").split()[:6]) or "Note"
    taken = {n["name"].lower() for n in notes}; base = rest; k = 2
    while rest.lower() in taken: rest = "%s (%d)" % (base, k); k += 1
    return rest
