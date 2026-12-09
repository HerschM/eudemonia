import re
from core import *
GIG = "Note: The gig is on the 14th, the set list is nearly done and the van is booked.\n"
SYSTEM = ("You sort one person's spoken thoughts into notes. Each note is about one specific thing: one task, one event, one problem, one plan, one decision or one feeling. You are shown one note and one new thought. Decide whether the new thought is about the same specific thing as the note.\n"
 'Answer "same" when it is: the new thought continues the note, adds a detail, a next step or a result, or corrects something in it.\n'
 'Answer "other" when the new thought is about a different thing. A different task for the same client, a different event for the same person and a different worry are "other". How a thought begins ("And", "Oh and", "Also", "Sorry") does not matter, only what it is about.\n\n'
 'Example:\n' + GIG + 'New thought: Also ask Rhys if he can drive.\nAnswer: same\n\n'
 'Example:\n' + GIG + 'New thought: And the tomatoes need staking before the weekend.\nAnswer: other\n\n'
 'Example:\nNote: The survey on the flat found a crack in the chimney, about two thousand to fix. Ask the sellers to pay for it.\nNew thought: The agent rings back on Thursday, then we know if they agree.\nAnswer: same\n\n'
 'Example:\nNote: The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\nNew thought: Oh and Harlow want a quote for their bathroom, measure up on Tuesday.\nAnswer: other\n\n'
 'Example:\nNote: The tomatoes need staking before the weekend.\nNew thought: And the beans.\nAnswer: same\n\n'
 'Example:\nNote: I keep wondering whether I am any good at my job.\nNew thought: And Mum sounded tired on the phone, I should visit more often.\nAnswer: other\n\n'
 'Example:\nNote: Dentist on Thursday at 8.30, bring the insurance card.\nNew thought: No, the dentist is Friday, not Thursday.\nAnswer: same\n\n'
 'Example:\n' + GIG + 'New thought: Sorry, the car service is Tuesday, not Monday.\nAnswer: other')
G = 'root ::= "same" | "other"\n'
OPENER = re.compile(r"^(?:(?:oh|and|also|so|okay|ok|right|sorry|well|um|uh|anyway|plus)[,.]?\s+)+", re.I)
def ask(members, t, opts):
    words = int(opts.get("words", 60))
    note = cut(" ".join(m["text"] for m in members), words)
    text = cut(t["text"], 150)
    if opts.get("strip"):
        s = OPENER.sub("", text)
        if len(s.split()) >= 3: text = s[0].upper() + s[1:]
    user = "Note: %s\nNew thought: %s\nAnswer:" % (note, text)
    return gen(wrap(SYSTEM, user), grammar=G, n=3).strip()
