from core import *
SYSTEM = ("You sort one person's spoken thoughts into notes. A note is about one matter: one task, event, problem, plan, decision or feeling. You are shown one note and one new thought. Decide whether the new thought belongs in that note.\n"
 'Answer "same" when the new thought continues the matter of the note, adds a detail to it or corrects something in it.\n'
 'Answer "other" when the new thought is about another matter, also when both involve the same person, client, project or place, or are the same kind of thing (two different errands, two different worries).\n\n'
 'Example:\nNote: The gig is on the 14th, the set list is nearly done and the van is booked.\nNew thought: Also ask Rhys if he can drive the van.\nAnswer: same\n\n'
 'Example:\nNote: The gig is on the 14th, the set list is nearly done and the van is booked.\nNew thought: The tomatoes need staking before the weekend.\nAnswer: other\n\n'
 'Example:\nNote: The invoice for the Harlow kitchen is still unpaid, send a reminder on Monday.\nNew thought: Harlow also want a quote for their bathroom, measure up on Tuesday.\nAnswer: other\n\n'
 'Example:\nNote: The tomatoes need staking before the weekend.\nNew thought: And the beans.\nAnswer: same\n\n'
 'Example:\nNote: I keep wondering whether I am any good at my job.\nNew thought: Mum sounded tired on the phone, I should visit more often.\nAnswer: other\n\n'
 'Example:\nNote: Dentist on Thursday at 8.30, bring the insurance card.\nNew thought: No, the dentist is Friday, not Thursday.\nAnswer: same')
G = 'root ::= "same" | "other"\n'
def note_text(members, opts):
    words = int(opts.get("words", 60)); body = opts.get("body", "all")
    whole = " ".join(" ".join(m["text"] for m in members).split())
    if body == "first": return cut(members[0]["text"], words)
    if body == "ends":
        w = whole.split(" "); head = int(opts.get("head", 30)); tail = int(opts.get("tail", 40))
        if len(w) <= head + tail: return whole
        return " ".join(w[:head]) + " … " + " ".join(w[-tail:])
    return cut(whole, words)

def focus_text(members, thought, opts):
    """Start of the note, the stretch that shares most words with the thought, and its latest words."""
    import pw
    whole = " ".join(" ".join(m["text"] for m in members).split()); w = whole.split(" ")
    head = int(opts.get("head", 25)); mid = int(opts.get("mid", 30)); tail = int(opts.get("tail", 25))
    if len(w) <= head + mid + tail: return whole
    tw = pw.content(thought); best = None; score = 0
    for i in range(head, len(w) - tail - mid + 1, 10):
        sc = len(tw & pw.content(" ".join(w[i:i + mid])))
        if sc > score: best, score = i, sc
    if best is None:
        return " ".join(w[:head]) + " … " + " ".join(w[-(tail + mid):])
    return " ".join(w[:head]) + " … " + " ".join(w[best:best + mid]) + (" … " if best + mid < len(w) - tail else " ") + " ".join(w[-tail:])

def shown(members, t, opts):
    """The note as the question shows it."""
    if opts.get("body") == "focus":
        import pw
        n_words = len(" ".join(m["text"] for m in members).split())
        hidden = " ".join(" ".join(m["text"] for m in members).split()).split(" ")[30:-40]
        if n_words > int(opts.get("focusmin", 0)): return focus_text(members, t["text"], opts)
        if opts.get("numfocus") and n_words > 70 and pw.numbers(t["text"]) & pw.numbers(" ".join(hidden)):
            return focus_text(members, t["text"], opts)  # a number of the thought sits in the hidden middle
        return note_text(members, dict(opts, body="ends", head="30", tail="40"))
    return note_text(members, opts)

def ask(members, t, opts):
    user = "Note: %s\nNew thought: %s\nAnswer:" % (shown(members, t, opts), cut(t["text"], 150))
    return gen(wrap(SYSTEM, user), grammar=G, n=3).strip()
