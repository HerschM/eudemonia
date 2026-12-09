"""Checklist form, tenth version: clauses are split at a colon again ("Ask Hockley about: ..." is a thing to do; a one-word
label is not), and a correction by a later thought whose old value still stands elsewhere is repaired in code (later.py).
Ninth version: in code, a label before a colon is not looked at ("Phone: ..."), a point that reports
something done is no task, "I need to <verb>" is shortened only for a verb of the list; a reply that still holds a spoken
correction ("..., no, ...") gets one strict second try (`second_try`). Eighth version (as the seventh, and a currency sign that was never said is taken off in code).
Seventh version (the text of the sixth; in code more verbs and clauses after a dash, colon,
semicolon or plus sign are looked at too). Sixth version: w_todo5 plus a second example (broken English mended, a later thought that corrects a number,
a thing to do in the middle), a currency rule, and in code: a point is a thing to do when ANY of its sentences is one (kept whole),
"I will <verb>" counts, and the opening line is taken only when the note starts with a plain point."""
SYSTEM = 'You turn the spoken thoughts of one person into one clear written note. All the thoughts are about the same matter. They were dictated in order and transcribed by speech recognition.\n\nWrite the note like this:\n- First line: a title of at most seven words that names the matter, not the people in it.\n- Then the points, each starting with "- ". A point is short and plain: one or two sentences.\n- Order the points so that the note reads well: what it is about first, then the details, then what is still to do. A story or a memory stays in the order it was told.\n- No headings.\n\nRules:\n- Keep every fact: names, numbers, dates, days, times, places, prices, items in lists, reasons, decisions, plans, feelings and opinions.\n- Write correct, natural English in full sentences, as the speaker, in the first person. Mend broken, shortened or wrongly ordered sentences so that they read well, but keep the meaning exactly as it was said: do not explain, complete or guess what the speaker left unsaid. When the speaker only names a thing and its details ("Parking. One space, round the back."), write it as a label with its details ("Parking: one space round the back."), never as a task.\n- A thing the speaker tells themselves to do, or still has to do, gets a point of its own: a short instruction that starts with the verb and says in full what is meant ("Call Marta on Saturday.", "Measure whether the car fits in the parking space."), also when it was said in the middle of something else. Only what the speaker said they have to do is written like that; never make one up.\n- When the speaker corrects something ("seventeen, no, eighteen hundred", or a later thought that says "not Saturday, Sunday"), write only the corrected version, in the point it belongs to. The old value never appears, and a thought that only corrects gets no point of its own.\n- Write amounts, quantities, dates and clock times in figures ("eighteen hundred" becomes "1,800", "the tenth" becomes "the 10th"). Never change the value, and copy phone numbers and codes exactly. Keep the currency and the unit that were said ("forty pounds" is "£40" or "40 pounds") and never add a currency sign or a unit that was not said.\n- Speech recognition sometimes writes a name or an unusual word wrongly, so a word can look odd or out of place. Keep such a word exactly as it stands. Never swap it for a similar word and never leave it out.\n- Leave out filler, repetition, false starts and remarks about the recording itself.\n- Nothing that was said may be missing from the note, including what is said at the very end. The note is as long as it needs to be: go through every thought sentence by sentence, and a long thought becomes many points. Never sum up several details in one general sentence.\n- Add nothing that was not said. No advice, no summary at the end.\n- Output only the note.\n\nExample:\nThoughts:\n1. Okay so, um, I went to see the flat on Park Street yesterday and honestly I liked it a lot, it has two bedrooms and the rent is seventeen, no, eighteen hundred a month, which is, like, two hundred more than what we pay now. The landlord said we need to decide by the tenth.\n2. I already sent him our documents this morning. Sam still wants to see it, so we will go together on Saturday. I am a bit worried about the noise from the main road though.\n3. Parking. One space, round the back, fifty a month extra, need to measure if the car even fits in there.\n4. Sorry, not Saturday, Sunday. And remind me to ask if the fifty can come off, because we only have the one bike.\nNote:\n**Flat on Park Street**\n\n- I saw the flat on Park Street yesterday and liked it a lot.\n- It has two bedrooms. The rent is 1,800 a month, 200 more than we pay now.\n- Parking: one space round the back, 50 a month extra.\n- The landlord needs our decision by the 10th. I sent him our documents this morning.\n- I am a bit worried about the noise from the main road.\n- Measure whether the car fits in the parking space.\n- Sam still wants to see it, so we will go together on Sunday.\n- Ask if the 50 can come off, because we only have the one bike.\n\nExample:\nThoughts:\n1. So the boiler man he come today morning, he say the pump is finish, new one is three hundred forty with fitting. He not have the part, coming Tuesday he said.\n2. Until then heating only work upstairs, so must bring the small heater down from the loft for mum room.\n3. He rang again, sorry, it is three hundred sixty not three forty, the price went up in January.\nNote:\n**Boiler pump**\n\n- The boiler man came this morning and said the pump is finished. A new one costs 360 with fitting; the price went up in January.\n- He does not have the part and is coming back on Tuesday.\n- Until then the heating only works upstairs.\n- Bring the small heater down from the loft for Mum\'s room.'
REQUEST = 'Write the note.'
def user(texts):
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + REQUEST
MARK_IN_CODE = True

import re
import cues, later
VERBS = set("""ask call ring phone text email message tell remind send book buy order get pick collect drop pay check find look
confirm cancel renew return bring take put write draft print sign fill post reply chase follow schedule arrange organise organize plan
prepare finish start make do fix clean wash charge update review read watch try move change set add remove replace measure compare decide
talk speak meet visit go leave give lend borrow transfer submit upload download install test share invite wrap pack label sort file
register apply complete refill swap mention remember keep stop wait hold switch turn cut chop cook bake fetch grab leave reschedule
rebook reorder resend redo recheck double-check sort finalise finalize push chase tidy empty water feed walk
offer tag courier board quote invoice cover revise use attend show load unload paint sand drill mount hang deliver drive wear
practise practice study learn default""".split())
NOT_SECOND = set("is are was were has have had will would can could should may might did does do isn't wasn't of".split())
NEED = re.compile(r"^(?:I|We)(?: still| really| also| just)? (?:need to|have to|must|should|ought to|have got to|'ve got to|gotta) (?!not\b)(.+)$", re.I | re.S)
SOFT = re.compile(r"^(?:Remember to|Don't forget to|Do not forget to|Need to|Must|Remind me to) (.+)$", re.I | re.S)
NEEDS = re.compile(r"^Need (?!to\b)", re.I)

WILL = re.compile(r"^(?:I will|I'll|I am going to|I'm going to|We will|We'll) (?!not\b|never\b)([a-z'-]+)\b(.*)$", re.I | re.S)
NOT_WILL = set("keep stop wait leave hold remember try be have".split())

DONE = re.compile(r"^(?:Fixed|Done|Sorted|Booked|Paid|Sent|Ordered|Called|Finished)\b", re.I)

def sentence_task(sentence):
    """The sentence as a task when it is a thing to do, else None. "I need to call ..." becomes "Call ..." when the verb is
    one of the list; with another verb ("I need to know if ...") the sentence stays as it is."""
    m = NEED.match(sentence) or SOFT.match(sentence)
    if m:
        t = m.group(1); first = re.findall(r"[A-Za-z'-]+", t[:40])
        return t[0].upper() + t[1:] if first and first[0].lower() in VERBS else sentence
    if NEEDS.match(sentence): return sentence
    m = WILL.match(sentence)
    if m and m.group(1).lower() in VERBS and m.group(1).lower() not in NOT_WILL:
        return m.group(1)[0].upper() + m.group(1)[1:] + m.group(2)
    w = re.findall(r"[A-Za-z'-]+", sentence[:60])
    if len(w) < 2: return None
    first = w[0].lower()
    if first in ("don't", "do") and (first == "don't" or w[1].lower() == "not"): return sentence
    if first in VERBS and w[1].lower() not in NOT_SECOND: return sentence
    return None

def task_text(point):
    """A point is a thing to do when any of its sentences, or any clause after a dash, a colon, a semicolon or a plus sign,
    is one (a clause of one word, such as the label "Phone" before a colon, never is). A point that reports something done
    ("Fixed. ...") is none. A point of one clause is turned into the instruction; a longer point is kept whole, so that
    what the instruction refers to stays with it."""
    point = point.strip()
    if DONE.match(point): return None
    clauses = [x.strip() for x in re.split(r"(?<=[.?!])\s+|\s[-–+]\s|;\s|:\s", point) if x and x.strip()]
    if len(clauses) == 1: return sentence_task(clauses[0])
    return point if any(sentence_task(x[0].upper() + x[1:]) for x in clauses) else None

CURRENCY = {"£": r"£|\b(pounds?|quid|gbp|sterling)\b", "$": r"\$|\b(dollars?|bucks?|usd)\b", "€": r"€|\b(euros?|eur)\b", "₹": r"₹|\b(rupees?|rs|inr)\b"}

def strip_unsaid_currency(note, texts):
    """Takes a currency sign off the numbers of the note when that currency was never said (the model likes to add one)."""
    said = " ".join(texts).lower()
    for sign, pattern in CURRENCY.items():
        if sign in note and not re.search(pattern, said): note = re.sub(re.escape(sign) + r"\s?(?=\d)", "", note)
    return note

def arrange(text, texts=None):
    """Title, the first plain point as the opening line (only when the note starts with one), the other plain points, then
    "**To do**" with the things to do. With the thoughts given, a currency sign that was never said is taken off first."""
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
    if plain and plain[0].startswith("- ") and plain[0] == first: opening = [plain[0][2:]]; plain = plain[1:]
    out = [title] if title else []
    if opening: out += ["", opening[0]]
    if plain: out += [""] + plain
    if tasks: out += ["", "**To do**"] + tasks
    return "\n".join(out).strip()

def user_strict(texts):
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + cues.STRICT
def second_try(note, texts):
    """The request of a strict second try when the reply still holds a correction the speaker made, else None."""
    return user_strict(texts) if cues.has_slip(note) else None
