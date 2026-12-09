"""Prompt of the variant `subject` as built in the Dart lab (hint=on|off)."""
from core import cut, esc
BUDGET = 20
GIG='- Gig on the 14th: The gig is on the 14th, the set list is nearly done and the van is booked.\n'
TOM='- Tomato plants: The tomatoes need staking before the weekend.\n'
DOU='- Doubts about my job: I keep wondering whether I am any good at my job.\n'
SYSTEM=("You keep the notes of one person in order. Each note is about one matter: one project, event, person, problem, plan or list, and has a short name. The person's thoughts were spoken and transcribed by speech recognition, so some words may be wrong.\n\n"
 'You are shown the notes so far and one new thought. Answer with one line:\n'
 '- the name of a note, exactly as written, when the thought is about the same matter as that note: it continues it, adds a detail to it or corrects something in it;\n'
 '- "New:" and a name of two to five words for the matter, when the thought is about a different matter from all the notes.\n'
 'Different matters get different notes, also when they are of the same kind: two different worries are two notes, two different clients are two notes, two different errands are two notes. A short thought that means nothing on its own ("also the blue one") continues the note that the thought before it went to.\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+'The thought before this one went to: Tomato plants\nNew thought: Also ask Rhys if he can drive the van.\nAnswer: Gig on the 14th\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+'The thought before this one went to: Gig on the 14th\nNew thought: I keep wondering whether I am any good at my job.\nAnswer: New: Doubts about my job\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+DOU+'The thought before this one went to: Tomato plants\nNew thought: And the beans.\nAnswer: Tomato plants\n\n'
 'Example:\nNotes so far:\n'+GIG+TOM+DOU+'The thought before this one went to: Doubts about my job\nNew thought: Mum sounded tired on the phone, I should visit more often.\nAnswer: New: Visiting Mum\n\n'
 'Example:\nNotes so far: none\nNew thought: Renew the car insurance, it runs out on the 30th.\nAnswer: New: Car insurance renewal')

def build(shown, t, prev, opts):
    seed = int(opts.get("seed", 20))
    lines = ["- %s: %s" % (n["name"], cut(n["texts"][0], seed)) for n in shown]
    user = ("Notes so far:\n" + "\n".join(lines) + "\n") if lines else "Notes so far: none\n"
    if prev is not None and opts.get("hint", "on") == "on":
        user += "The thought before this one went to: %s\n" % prev["name"]
    user += "New thought: %s\nAnswer:" % cut(t["text"], 150)
    fresh = 'fresh ::= [A-Za-z0-9] [^\\n]{1,47}\n'
    if not shown: return user, 'root ::= "New: " fresh\n' + fresh
    return user, 'root ::= existing | "New: " fresh\nexisting ::= ' + " | ".join('"%s"' % esc(n["name"]) for n in shown) + "\n" + fresh

def parse(reply, shown, notes):
    for n in shown:
        if n["name"] == reply: return n
    rest = reply[4:].strip() if reply.startswith("New:") else reply
    rest = " ".join(rest.rstrip(".").split()[:6]) or "Note"
    for n in shown:
        if n["name"].lower() == rest.lower(): return n
    taken = {n["name"].lower() for n in notes}; base = rest; k = 2
    while rest.lower() in taken: rest = "%s (%d)" % (base, k); k += 1
    return rest
