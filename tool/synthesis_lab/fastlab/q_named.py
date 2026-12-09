from core import *
import q_same1
NAME_SYS = ("You name notes. You are shown the first thought of a note. Write a name for the matter it is about, in two to five words: the project, event, person, problem or plan, not the single detail.\n\n"
 "Example:\nThought: The gig is on the 14th, the set list is nearly done and the van is booked.\nName: Gig on the 14th\n\n"
 "Example:\nThought: I keep wondering whether I am any good at my job.\nName: Doubts about my job\n\n"
 "Example:\nThought: Renew the car insurance, it runs out on the 30th.\nName: Car insurance renewal")
_names = {}
def name_of(first):
    if first not in _names:
        _names[first] = gen(wrap(NAME_SYS, "Thought: %s\nName:" % cut(first, 80)), grammar='root ::= [A-Za-z0-9] [^\\n]{1,47}\n', n=14).strip()
    return _names[first]
GIG = "Note (Gig on the 14th): The gig is on the 14th, the set list is nearly done and the van is booked.\n"
SYSTEM = (q_same1.SYSTEM.split("\n\nExample:")[0].replace("You are shown one note and one new thought.", "You are shown one note, with its name in brackets, and one new thought.") + "\n\n"
 'Example:\n' + GIG + 'New thought: Also ask Rhys if he can drive the van.\nAnswer: same\n\n'
 'Example:\n' + GIG + 'New thought: The tomatoes need staking before the weekend.\nAnswer: other\n\n'
 'Example:\nNote (Harlow kitchen invoice): The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\nNew thought: Harlow also want a quote for their bathroom, measure up on Tuesday.\nAnswer: other\n\n'
 'Example:\nNote (Tomato plants): The tomatoes need staking before the weekend.\nNew thought: And the beans.\nAnswer: same\n\n'
 'Example:\nNote (Doubts about my job): I keep wondering whether I am any good at my job.\nNew thought: Mum sounded tired on the phone, I should visit more often.\nAnswer: other\n\n'
 'Example:\nNote (Dentist appointment): Dentist on Thursday at 8.30, bring the insurance card.\nNew thought: No, the dentist is Friday, not Thursday.\nAnswer: same')
G = 'root ::= "same" | "other"\n'
def ask(members, t, opts):
    note = cut(" ".join(m["text"] for m in members), int(opts.get("words", 60)))
    user = "Note (%s): %s\nNew thought: %s\nAnswer:" % (name_of(members[0]["text"]), note, cut(t["text"], 150))
    return gen(wrap(SYSTEM, user), grammar=G, n=3).strip()
