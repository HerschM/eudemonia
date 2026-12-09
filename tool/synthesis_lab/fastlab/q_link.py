from core import *
GIG = "Note: The gig is on the 14th, the set list is nearly done and the van is booked.\n"
SYSTEM = ("You sort one person's spoken thoughts into notes. A note is about one matter: one task, event, problem, plan, decision or feeling. You are shown one note and one new thought. Decide whether the new thought belongs in that note.\n"
 'First write the link: what in the note the new thought goes on about, in a few words, or "none" when it goes on about nothing in the note. Then the answer.\n'
 'Answer "same" when the new thought continues the matter of the note, adds a detail to it or corrects something in it.\n'
 'Answer "other" when the new thought is about another matter, also when both involve the same person, client, project or place, or are the same kind of thing (two different errands, two different worries).\n\n'
 'Example:\n' + GIG + 'New thought: Also ask Rhys if he can drive.\nLink: driving the van to the gig\nAnswer: same\n\n'
 'Example:\n' + GIG + 'New thought: The tomatoes need staking before the weekend.\nLink: none\nAnswer: other\n\n'
 'Example:\nNote: The survey on the flat found a crack in the chimney, about two thousand to fix. Ask the sellers to pay for it.\nNew thought: The agent rings back on Thursday, then we know if they agree.\nLink: whether the sellers agree to pay\nAnswer: same\n\n'
 'Example:\nNote: The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\nNew thought: Harlow also want a quote for their bathroom, measure up on Tuesday.\nLink: none, another job for Harlow\nAnswer: other\n\n'
 'Example:\nNote: The tomatoes need staking before the weekend.\nNew thought: And the beans.\nLink: the beans need staking too\nAnswer: same\n\n'
 'Example:\nNote: I keep wondering whether I am any good at my job.\nNew thought: Mum sounded tired on the phone, I should visit more often.\nLink: none\nAnswer: other\n\n'
 'Example:\nNote: Dentist on Thursday at 8.30, bring the insurance card.\nNew thought: No, the dentist is Friday, not Thursday.\nLink: the day of the dentist appointment\nAnswer: same')
G = 'root ::= "Link: " [^\\n]{2,70} "\\nAnswer: " ("same" | "other")\n'
LINKS = []
def ask(members, t, opts):
    words = int(opts.get("words", 60))
    note = cut(" ".join(m["text"] for m in members), words)
    user = "Note: %s\nNew thought: %s" % (note, cut(t["text"], 150))
    raw = gen(wrap(SYSTEM, user), grammar=G, n=40).strip()
    LINKS.append(raw.replace("\n", " | "))
    return "same" if raw.endswith("same") else "other"
