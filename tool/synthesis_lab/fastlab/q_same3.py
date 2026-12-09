from core import *
GIG = "Note: The gig is on the 14th, the set list is nearly done and the van is booked.\n"
SYSTEM = ("You sort one person's spoken thoughts into notes. A note is about one matter: one task, event, problem, plan, decision or feeling. You are shown one note and one new thought. Decide whether the new thought belongs in that note.\n"
 'Answer "same" when the new thought goes on about the matter of the note: the next step, another detail, a result or a correction, or it refers back to the note ("they", "it", "that one", "the meeting") without saying what it means.\n'
 'Answer "other" when the new thought has a matter of its own: another task, another event, another problem or another feeling. It is also "other" when it only shares a person, a client, a project or a place with the note, or is the same kind of thing (two different errands, two different worries).\n\n'
 'Example:\n' + GIG + 'New thought: Also ask Rhys if he can drive.\nAnswer: same\n\n'
 'Example:\n' + GIG + 'New thought: The tomatoes need staking before the weekend.\nAnswer: other\n\n'
 'Example:\nNote: The survey on the flat found a crack in the chimney, about two thousand to fix. Ask the sellers to pay for it.\nNew thought: The agent rings back on Thursday, then we know if they agree.\nAnswer: same\n\n'
 'Example:\nNote: The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\nNew thought: Harlow also want a quote for their bathroom, measure up on Tuesday.\nAnswer: other\n\n'
 'Example:\nNote: The tomatoes need staking before the weekend.\nNew thought: And the beans.\nAnswer: same\n\n'
 'Example:\nNote: I keep wondering whether I am any good at my job.\nNew thought: Mum sounded tired on the phone, I should visit more often.\nAnswer: other\n\n'
 'Example:\nNote: Dentist on Thursday at 8.30, bring the insurance card.\nNew thought: No, the dentist is Friday, not Thursday.\nAnswer: same\n\n'
 "Example:\nNote: Mia's school play is on Friday at six, bring the camera.\nNew thought: Mia needs new football boots, size three.\nAnswer: other")
G = 'root ::= "same" | "other"\n'
def ask(members, t, opts):
    words = int(opts.get("words", 60))
    note = cut(" ".join(m["text"] for m in members), words)
    user = "Note: %s\nNew thought: %s\nAnswer:" % (note, cut(t["text"], 150))
    return gen(wrap(SYSTEM, user), grammar=G, n=3).strip()
