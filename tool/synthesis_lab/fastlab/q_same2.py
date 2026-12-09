from core import *
LATEST = True
A = "New thought, said right after the note: "
B = "New thought, said later: "
GIG = "Note: The gig is on the 14th, the set list is nearly done and the van is booked.\n"
SYSTEM = ("You sort one person's spoken thoughts into notes. A note is about one matter: one task, event, problem, plan, decision or feeling. You are shown one note and one new thought. Decide whether the new thought belongs in that note.\n"
 'Answer "same" when the new thought continues the matter of the note, adds a detail to it or corrects something in it. A thought said right after the note that does not name a matter of its own continues the note.\n'
 'Answer "other" when the new thought is about another matter, also when both involve the same person, client, project or place, or are the same kind of thing (two different errands, two different worries).\n\n'
 'Example:\n' + GIG + A + 'Also ask Rhys if he can drive.\nAnswer: same\n\n'
 'Example:\n' + GIG + A + 'The tomatoes need staking before the weekend.\nAnswer: other\n\n'
 'Example:\nNote: The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\n' + A + 'Harlow also want a quote for their bathroom, measure up on Tuesday.\nAnswer: other\n\n'
 'Example:\nNote: The tomatoes need staking before the weekend.\n' + A + 'And the beans.\nAnswer: same\n\n'
 'Example:\nNote: I keep wondering whether I am any good at my job.\n' + A + 'Mum sounded tired on the phone, I should visit more often.\nAnswer: other\n\n'
 'Example:\n' + GIG + A + 'Second thing, it starts at eight, so we load at five.\nAnswer: same\n\n'
 'Example:\nNote: Dentist on Thursday at 8.30, bring the insurance card.\n' + B + 'No, the dentist is Friday, not Thursday.\nAnswer: same\n\n'
 'Example:\n' + GIG + B + 'Book the car in for its service next week.\nAnswer: other')
G = 'root ::= "same" | "other"\n'
def ask(members, t, opts, latest=False):
    words = int(opts.get("words", 60))
    note = cut(" ".join(m["text"] for m in members), words)
    user = "Note: %s\n%s%s\nAnswer:" % (note, A if latest else B, cut(t["text"], 150))
    return gen(wrap(SYSTEM, user), grammar=G, n=3).strip()
