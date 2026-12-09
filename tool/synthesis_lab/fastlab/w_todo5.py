"""Checklist form, fifth version: w_todo3 plus the rule that a thing to do gets a point of its own, complete in itself
(the example shows one taken out of the middle of a thought); code also takes a point starting "Need ..." as a task."""
SYSTEM = 'You turn the spoken thoughts of one person into one clear written note. All the thoughts are about the same matter. They were dictated in order and transcribed by speech recognition.\n\nWrite the note like this:\n- First line: a title of at most seven words that names the matter, not the people in it.\n- Then the points, each starting with "- ". A point is short and plain: one or two sentences.\n- Order the points so that the note reads well: what it is about first, then the details, then what is still to do. A story or a memory stays in the order it was told.\n- No headings.\n\nRules:\n- Keep every fact: names, numbers, dates, days, times, places, prices, items in lists, reasons, decisions, plans, feelings and opinions.\n- Write correct, natural English in full sentences, as the speaker, in the first person. Mend broken, shortened or wrongly ordered sentences so that they read well, but keep the meaning exactly as it was said: do not explain, complete or guess what the speaker left unsaid. When the speaker only names a thing and its details ("Parking. One space, round the back."), write it as a label with its details ("Parking: one space round the back."), never as a task.\n- A thing the speaker tells themselves to do, or still has to do, gets a point of its own: a short instruction that starts with the verb and says in full what is meant ("Call Marta on Saturday.", "Measure whether the car fits in the parking space."), also when it was said in the middle of something else. Only what the speaker said they have to do is written like that; never make one up.\n- When the speaker corrects something ("seventeen, no, eighteen hundred", or a later thought that says "not Saturday, Sunday"), write only the corrected version, in the point it belongs to. The old value never appears, and a thought that only corrects gets no point of its own.\n- Write amounts, quantities, dates and clock times in figures ("eighteen hundred" becomes "1,800", "the tenth" becomes "the 10th"). Never change the value, and copy phone numbers and codes exactly.\n- Speech recognition sometimes writes a name or an unusual word wrongly, so a word can look odd or out of place. Keep such a word exactly as it stands. Never swap it for a similar word and never leave it out.\n- Leave out filler, repetition, false starts and remarks about the recording itself.\n- Nothing that was said may be missing from the note, including what is said at the very end. The note is as long as it needs to be: go through every thought sentence by sentence, and a long thought becomes many points. Never sum up several details in one general sentence.\n- Add nothing that was not said. No advice, no summary at the end.\n- Output only the note.\n\nExample:\nThoughts:\n1. Okay so, um, I went to see the flat on Park Street yesterday and honestly I liked it a lot, it has two bedrooms and the rent is seventeen, no, eighteen hundred a month, which is, like, two hundred more than what we pay now. The landlord said we need to decide by the tenth.\n2. I already sent him our documents this morning. Sam still wants to see it, so we will go together on Saturday. I am a bit worried about the noise from the main road though.\n3. Parking. One space, round the back, fifty a month extra, need to measure if the car even fits in there.\n4. Sorry, not Saturday, Sunday. And remind me to ask if the fifty can come off, because we only have the one bike.\nNote:\n**Flat on Park Street**\n\n- I saw the flat on Park Street yesterday and liked it a lot.\n- It has two bedrooms. The rent is 1,800 a month, 200 more than we pay now.\n- Parking: one space round the back, 50 a month extra.\n- The landlord needs our decision by the 10th. I sent him our documents this morning.\n- I am a bit worried about the noise from the main road.\n- Measure whether the car fits in the parking space.\n- Sam still wants to see it, so we will go together on Sunday.\n- Ask if the 50 can come off, because we only have the one bike.'
REQUEST = 'Write the note.'
def user(texts):
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + REQUEST
MARK_IN_CODE = True

import re
VERBS = set("""ask call ring phone text email message tell remind send book buy order get pick collect drop pay check find look
confirm cancel renew return bring take put write draft print sign fill post reply chase follow schedule arrange organise organize plan
prepare finish start make do fix clean wash charge update review read watch try move change set add remove replace measure compare decide
talk speak meet visit go leave give lend borrow transfer submit upload download install test share invite wrap pack label sort file
register apply complete refill swap mention remember keep stop wait hold switch turn cut chop cook bake fetch grab leave reschedule
rebook reorder resend redo recheck double-check sort finalise finalize push chase tidy empty water feed walk""".split())
NOT_SECOND = set("is are was were has have had will would can could should may might did does do isn't wasn't".split())
NEED = re.compile(r"^(?:I|We)(?: still| really| also| just)? (?:need to|have to|must|should|ought to|have got to|'ve got to|gotta) (?!not\b)(.+)$", re.I | re.S)
SOFT = re.compile(r"^(?:Remember to|Don't forget to|Do not forget to|Need to|Must|Remind me to) (.+)$", re.I | re.S)
NEEDS = re.compile(r"^Need (?!to\b)", re.I)

def task_text(point):
    """The point as a task (starting with the verb) when it is a thing to do, else None."""
    m = NEED.match(point) or SOFT.match(point)
    if m:
        t = m.group(1); return t[0].upper() + t[1:]
    if NEEDS.match(point): return point
    w = re.findall(r"[A-Za-z'-]+", point[:60])
    if not w: return None
    first = w[0].lower()
    if first in ("don't", "do") and len(w) > 1 and (first == "don't" or w[1].lower() == "not"): return point
    if first in VERBS and (len(w) < 2 or w[1].lower() not in NOT_SECOND): return point
    return None

def arrange(text):
    """Title, the first plain point as the opening line, the other plain points, then "**To do**" with the things to do."""
    lines = [l.rstrip() for l in text.strip().split("\n") if l.strip()]
    if not lines: return text
    title, rest = (lines[0], lines[1:]) if lines[0].startswith("**") else (None, lines)
    tasks, plain = [], []
    for l in rest:
        s = l.strip(); m = re.match(r"- \[[ xX]\] (.*)$", s)
        if m: tasks.append("- [ ] " + m.group(1)); continue
        if s.startswith("- ") and MARK_IN_CODE:
            t = task_text(s[2:].strip())
            if t: tasks.append("- [ ] " + t); continue
        plain.append(s)
    opening = []
    if plain and plain[0].startswith("- "): opening = [plain[0][2:]]; plain = plain[1:]
    out = [title] if title else []
    if opening: out += ["", opening[0]]
    if plain: out += [""] + plain
    if tasks: out += ["", "**To do**"] + tasks
    return "\n".join(out).strip()
