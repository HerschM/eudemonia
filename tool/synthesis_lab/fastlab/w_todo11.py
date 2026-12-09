"""Checklist form, eleventh version: the text of the tenth for the model; in code, what the user marked in the second review
(2026-12-09): more things to do are recognised (obligations with any subject: "must", "has to", "needs to"; "I need <thing>";
"I'm going to ask ..." and the like in the middle of a sentence; an instruction after a comma: "If ..., take her to ...",
"Meena madam, ask her tonight"; more verbs), "I have to stop ..." is none, a currency WORD that was never said is taken off
like a currency sign, and the first point becomes the opening line only when it is a sentence of five words or more (the
first item of a list stays a point)."""
import re
import cues, later
import w_todo10 as B

SYSTEM = B.SYSTEM; REQUEST = B.REQUEST; user = B.user; user_strict = B.user_strict; second_try = B.second_try
NOT_SECOND = B.NOT_SECOND; NOT_WILL = B.NOT_WILL; DONE = B.DONE; NEED = B.NEED; SOFT = B.SOFT; NEEDS = B.NEEDS; WILL = B.WILL
VERBS = B.VERBS | set("""run build deploy merge ship commit save film edit publish clear wipe vacuum mow iron defrost marinate soak boil fry
grill rinse scrub sweep mop hoover rename reset restart reboot upgrade scan shred withdraw negotiate accept decline
approve enrol enroll subscribe unsubscribe postpone carry lift unpack assemble mend sew glue tape tighten loosen oil
sharpen prune weed harvest pull open close lock unlock shut plug unplug connect disconnect sync photocopy photograph
respond forward reserve hire greet thank congratulate apologise apologize warn inform notify brief train teach
rehearse memorise memorize verify validate proofread listen weigh calculate choose select prep purchase sell donate
refuel extend ping nudge let explain describe rewrite uninstall delete translate transcribe resubmit recalculate
remeasure reprint recharge""".split())
# After "need to / have to / must / should", these are states of mind, not things to do.
NOT_OBLIGED = set("stop feel think admit accept calm relax rest sleep breathe".split())
LEAD = re.compile(r"^(?:so|and|then|also|but|please|plus|or|and then|so then)\s+", re.I)
# In the middle of a sentence: the speaker says what they will or have to do.
FIRST_PERSON = re.compile(r"\b(?:I'm going to|I am going to|I will|I'll|I have to|I need to|I must|I should|we need to|we have to|we must|we should|we will|we'll)\s+(?!not\b|never\b)([a-z'-]+)", re.I)
# An obligation with any subject: "Dr Hollis must deliver ...", "the report must be filed", "the cash box has to come ...".
OBLIGED = re.compile(r"\b(?:must|has to|have to|needs to|need to)\s+(?!have\b|not\b)(be\s+)?([a-z'-]+)", re.I)
# After "must be", only something that is done to a thing counts ("must be filed"), not a state ("must be three days old").
PARTICIPLE = re.compile(r"(?:ed|en|ne|wn|nt|ld|id|pt|ft|ught|aid|ade|old|one)$", re.I)
NARRATION = re.compile(r"^(?:I|We)\s+[a-z]+", re.I)
NEED_THING = re.compile(r"^(?:I|We)(?: still| really| also| just)? need (?!to\b)\S", re.I)
MONEY_WORD = {"£": r"pounds?|quid", "$": r"dollars?|bucks?", "€": r"euros?", "₹": r"rupees?"}

def sentence_task(sentence):
    """The sentence as a task when it is a thing to do, else None (see the module text)."""
    m = NEED.match(sentence) or SOFT.match(sentence)
    if m:
        t = m.group(1); first = re.findall(r"[A-Za-z'-]+", t[:40])
        if first and first[0].lower() in NOT_OBLIGED: return None
        return t[0].upper() + t[1:] if first and first[0].lower() in VERBS else sentence
    if NEEDS.match(sentence) or NEED_THING.match(sentence): return sentence
    m = WILL.match(sentence)
    if m and m.group(1).lower() in VERBS and m.group(1).lower() not in NOT_WILL:
        return m.group(1)[0].upper() + m.group(1)[1:] + m.group(2)
    w = re.findall(r"[A-Za-z'-]+", sentence[:60])
    if len(w) < 2: return None
    first = w[0].lower()
    if first in ("don't", "do") and (first == "don't" or w[1].lower() == "not"): return sentence
    if first in VERBS and w[1].lower() not in NOT_SECOND: return sentence
    for m in FIRST_PERSON.finditer(sentence):
        v = m.group(1).lower()
        if v in VERBS and v not in NOT_WILL and v not in NOT_OBLIGED: return sentence
    for m in OBLIGED.finditer(sentence):
        v = m.group(2).lower()
        if v in NOT_OBLIGED: continue
        if m.group(1) and not PARTICIPLE.search(v): continue
        return sentence
    return None

def _after_comma(clause):
    """The instructions that follow a comma inside a clause: "If ..., take her to ...", "Meena madam, ask her tonight"."""
    if NARRATION.match(clause): return False  # "I cleaned the kitchen, ..., and put on a podcast" tells what happened
    for part in clause.split(", ")[1:]:
        part = LEAD.sub("", part.strip())
        w = re.findall(r"[A-Za-z'-]+", part[:60])
        if len(w) >= 3 and w[0].lower() in VERBS and w[0].lower() not in NOT_WILL and w[1].lower() not in NOT_SECOND: return True
    return False

def task_text(point):
    """A point is a thing to do when any of its sentences, or any clause after a dash, a colon, a semicolon, a plus sign or
    (for a plain instruction) a comma, is one. A point that reports something done is none. A point of one clause that IS the
    instruction is turned into it; any other point is kept whole, so that what the instruction refers to stays with it."""
    point = point.strip()
    if DONE.match(point): return None
    clauses = [LEAD.sub("", x.strip()) for x in re.split(r"(?<=[.?!])\s+|\s[-–+]\s|;\s|:\s", point) if x and x.strip()]
    clauses = [c for c in clauses if c]
    if len(clauses) == 1:
        t = sentence_task(clauses[0])
        if t: return t if clauses[0] == point.lstrip(": ") or t != clauses[0] else point  # a colon left at the start is no part of the point
        return point if _after_comma(clauses[0]) else None
    return point if any(sentence_task(x[0].upper() + x[1:]) or _after_comma(x) for x in clauses) else None

def strip_unsaid_currency(note, texts):
    """Takes a currency sign or currency word off the numbers of the note when that currency was never said."""
    said = " ".join(texts).lower()
    for sign, pattern in B.CURRENCY.items():
        if re.search(pattern, said): continue
        if sign in note: note = re.sub(re.escape(sign) + r"\s?(?=\d)", "", note)
        note = re.sub(r"(\d[\d,.]*) (?:%s)\b" % MONEY_WORD[sign], r"\1", note, flags=re.I)
    return note

def _opening_ok(point):
    """The first point can stand as the opening line: a sentence of five words or more, not the first item of a list."""
    return len(point.split()) >= 5

def arrange(text, texts=None):
    if texts: text = strip_unsaid_currency(text, texts)
    text = later.apply_later_corrections(text)
    lines = [l.rstrip() for l in text.strip().split("\n") if l.strip()]
    if not lines: return text
    title, rest = (lines[0], lines[1:]) if lines[0].startswith("**") else (None, lines)
    tasks, plain = [], []
    for l in rest:
        s = l.strip(); m = re.match(r"- \[[ xX]\] (.*)$", s)
        if m: tasks.append("- [ ] " + m.group(1)); continue
        if s.startswith("- "):
            t = task_text(s[2:].strip())
            if t: tasks.append("- [ ] " + t); continue
        plain.append(s)
    opening = []
    first = next((l.strip() for l in rest if l.strip()), "")
    if plain and plain[0].startswith("- ") and plain[0] == first and _opening_ok(plain[0][2:]): opening = [plain[0][2:]]; plain = plain[1:]
    out = [title] if title else []
    if opening: out += ["", opening[0]]
    if plain: out += [""] + plain
    if tasks: out += ["", "**To do**"] + tasks
    return "\n".join(out).strip()
