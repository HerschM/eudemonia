from core import *
from q_same1 import note_text
GIG = "Note: The gig is on the 14th, the set list is nearly done and the van is booked.\n"
SYSTEM = ("You sort one person's spoken thoughts into notes. A note is about one subject: one project, one event, one case or job, one problem, one plan or one feeling. You are shown one note and one new thought. Decide whether the new thought belongs in that note.\n"
 'Answer "same" when the new thought is about the subject of the note: another detail, step, person, cost or change that belongs to that same project, event, case, problem or plan, or a correction of something in it.\n'
 'Answer "other" when the new thought is about a different subject. Sharing only a person or a place is not enough: another event for the same person is "other", another job for the same client is "other", another worry is "other".\n\n'
 'Example:\n' + GIG + 'New thought: Also ask Rhys if he can drive.\nAnswer: same\n\n'
 'Example:\n' + GIG + 'New thought: The tomatoes need staking before the weekend.\nAnswer: other\n\n'
 'Example:\nNote: The survey on the flat found a crack in the chimney, about two thousand to fix. Ask the sellers to pay for it.\nNew thought: The agent rings back on Thursday, then we know if they agree.\nAnswer: same\n\n'
 'Example:\nNote: The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\nNew thought: Harlow also want a quote for their bathroom, measure up on Tuesday.\nAnswer: other\n\n'
 'Example:\nNote: Wedding menu for Saturday: two rice dishes and grilled chicken for 180 guests.\nNew thought: Hire fourteen more serving dishes, and the second van for the tables.\nAnswer: same\n\n'
 'Example:\nNote: I keep wondering whether I am any good at my job.\nNew thought: Mum sounded tired on the phone, I should visit more often.\nAnswer: other\n\n'
 'Example:\nNote: Dentist on Thursday at 8.30, bring the insurance card.\nNew thought: No, the dentist is Friday, not Thursday.\nAnswer: same\n\n'
 "Example:\nNote: Mia's school play is on Friday at six, bring the camera.\nNew thought: Mia needs new football boots, size three.\nAnswer: other")
G = 'root ::= "same" | "other"\n'
def ask(members, t, opts):
    user = "Note: %s\nNew thought: %s\nAnswer:" % (note_text(members, opts), cut(t["text"], 150))
    return gen(wrap(SYSTEM, user), grammar=G, n=3).strip()
