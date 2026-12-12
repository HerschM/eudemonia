"""Pointer-phrase lab ("the latter", "the former", "the first one", "respectively", "the other way round", "either way",
"vice versa"): the pointer detector, the request additions that were tried, the runner that does what the app does for the
checklist form (first try, strict second try for a spoken correction left in) and the code checks on a reply.
Texts of invented sessions only: the cases are in ptr_cases.json. Run from inside fastlab/ (standard library only)."""
import json
import os
import re
import core
import cues
import w_todo11 as T
import w_journal5 as J

HERE = os.path.dirname(os.path.abspath(__file__))

def cases():
    return json.load(open(os.path.join(HERE, "ptr_cases.json")))

# A phrase that points back to something said before. "the later" is a speech-recognition slip of "the latter".
POINTER = re.compile(
    r"\b(?:the (?:latter|former)\b"
    r"|the later (?=(?:is|was|would|will|has|costs|means|gets|goes)\b)"
    r"|the (?:first|second|third|last) (?:one|option|choice|alternative)s?\b"
    r"|respectively\b"
    r"|the other way (?:round|around)\b"
    r"|either way\b"
    r"|vice versa\b)", re.I)

# The narrow trigger: only "the latter" / "the former" (and the speech-recognition slip "the later is ...").
LF = re.compile(r"\bthe (?:latter|former)\b|\bthe later (?=(?:is|was|would|will|has|costs|means|gets|goes)\b)", re.I)
TRIGGER = POINTER

def has_pointer(texts):
    """True when a thought holds a trigger phrase (the wide list POINTER, or LF when ptr_run is started with --trigger lf)."""
    return any(TRIGGER.search(t) for t in texts)

def budget(texts):
    return round(1.3 * sum(len(t.split()) for t in texts)) + 96

# The request additions that were tried (appended to "Write the note." only when a thought holds a pointer phrase).
VARIANTS = {
    "A_verbatim": 'Some thoughts point back to something said before ("the latter", "the former", "the first one", "respectively", "the other way round", "either way"). Keep the sentence with the pointer and the sentence it points back to word for word.',
    "B_resolve": 'Where a thought says "the latter", "the former", "the first one", "the second one", "respectively" or the like, replace the phrase by what it refers to, but only when that is certain; otherwise keep the phrase and keep the sentence it refers to.',
    "C_keepornot": 'Keep every "or not" and every alternative as it was said, and keep each pointer ("the latter", "the former", "the first one", "respectively", ...) together with the alternatives it points back to, in the order they were said.',
    "D_combined": 'Keep every alternative the speaker named, with every "or not", in the order said. A thought that points back to one of them ("the latter", "the former", "the first one", "respectively", "the other way round", "either way") stays as it was said, next to the sentence it points back to.',
    "E_name": 'When a thought says "the latter", "the former", "the first one", "the second one" or "respectively", write out which thing is meant in the speaker\'s own words, and keep both alternatives.',
    "F_questions": 'Write each "whether ... or not" question as its own sentence with its "or not", and keep a sentence that says "the latter", "the former", "the first one" or "respectively" as it was said, directly after the question or list it points back to.',
    "G_same": 'Do not change what "the latter", "the former", "the first one", "the second one", "respectively", "the other way round", "either way" or "vice versa" refers to: say it with the speaker\'s own words for the thing it refers to, and keep every alternative and every "or not" the speaker named.',
    "H1_two": 'A thought says "the latter" or "the former". Keep the sentence with it and the sentence before it as they were said, with every "or not".',
    "H2_alt": 'A thought says "the latter" or "the former": keep each alternative it can point to, with every "or not", in the order said, and keep "the latter" or "the former" as it was said.',
    "A2_verbatim_rest": 'Some thoughts point back to something said before ("the latter", "the former", "the first one", "respectively", "the other way round", "either way"). Keep the sentence with the pointer and the sentence it points back to word for word. Write everything else as usual.',
    "A3_copy": 'When a thought says "the latter", "the former", "the first one", "the second one", "respectively", "the other way round", "either way" or "vice versa", copy that sentence and the sentence it points back to word for word, with every "or not" and every "not". Write everything else as usual.',
}

def request(texts, add=None, strict=False):
    base = cues.STRICT if strict else T.REQUEST
    if add and has_pointer(texts):
        base = base + " " + add
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + base

def write_todo(texts, add=None, extra_strict=None):
    """The checklist note as the app writes it: the reply, the arranged note, one strict second try for a correction left in.
    extra_strict: a request addition used only for a retry decided by a code check (see retry())."""
    prompt = core.wrap(T.SYSTEM, request(texts, add))
    raw = core.gen(prompt, n=budget(texts))
    retried = False
    if cues.has_slip(raw):
        raw = core.gen(core.wrap(T.SYSTEM, request(texts, add, strict=True)), n=budget(texts)); retried = True
    return {"raw": raw, "note": T.arrange(raw, texts), "slip_retry": retried}

def write_journal(texts, add=None):
    """The diary entry as the app writes it: the reply, and one strict second try (longer than the thoughts allow, or a
    correction left in), as w_journal5.second_try decides. The addition goes after every request of the Journal form."""
    def user(base):
        if add and has_pointer(texts): base = base + " " + add
        return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + base
    raw = core.gen(core.wrap(J.SYSTEM, user(J.REQUEST)), n=budget(texts))
    retried = False
    if J.too_long(raw, texts):
        raw = core.gen(core.wrap(J.SYSTEM, user(J.REQUEST_STRICT)), n=budget(texts)); retried = True
    elif cues.has_slip(raw):
        raw = core.gen(core.wrap(J.SYSTEM, user(J.STRICT_SLIP)), n=budget(texts)); retried = True
    return {"raw": raw, "note": raw.strip(), "slip_retry": retried}

# ---- side effects, measured in code -------------------------------------------------------------------------------
def words(s):
    return re.findall(r"[A-Za-z0-9'£$€₹,.%]+", s)

def side_effects(texts, note, base_note):
    """Length against 1.3 * input words + 30, headings beyond the title and "**To do**", checklist items against the baseline."""
    n_in = sum(len(t.split()) for t in texts)
    body = [l for l in note.split("\n") if l.strip()]
    heads = [l for l in body if (l.startswith("#") or (l.startswith("**") and l.strip() != "**To do**" and l is not body[0]))]
    def boxes(n): return len(re.findall(r"^- \[ \]", n, re.M))
    return {"words": len(note.split()), "limit": round(1.3 * n_in + 30), "too_long": len(note.split()) > 1.3 * n_in + 30,
            "extra_headings": len(heads), "boxes": boxes(note), "boxes_base": boxes(base_note)}

def facts(texts):
    """Figures and capitalised names of the thoughts: a rough, code-only fact list for 'dropped a fact' flags."""
    s = " ".join(texts)
    nums = set(re.findall(r"\d[\d,.]*", s))
    names = set(m for m in re.findall(r"(?<![.!?] )(?<!^)\b[A-Z][a-z]{2,}\b", s))
    return nums, names

def missing_facts(texts, note):
    nums, names = facts(texts)
    low = note
    return sorted(n for n in names if n not in low) + sorted(n for n in nums if n.rstrip(",.") not in low)

# ---- code checks on a reply ---------------------------------------------------------------------------------------
def sentences(text):
    return [s.strip() for s in re.split(r"(?<=[.?!])\s+", " ".join(text.split())) if s.strip()]

STOP = set("the a an and or of to in on at is are was were it its i my me we our you your for with as be been that this he she they them his her their do not no but so if then than there have has had will would can could just very".split())

def content_words(s):
    return set(w for w in re.findall(r"[a-z0-9']+", s.lower()) if w not in STOP and len(w) > 1)

def pointer_sentences(texts):
    """[(index of thought, sentence with the pointer, the sentence before it (in the same thought or the last of the previous))]"""
    out = []
    prev_last = None
    for t in texts:
        ss = sentences(t)
        for i, s in enumerate(ss):
            if POINTER.search(s):
                before = ss[i - 1] if i > 0 else prev_last
                out.append((s, before))
        if ss: prev_last = ss[-1]
    return out

def check_missing_pointer(texts, note):
    """Check 1: a thought holds a pointer phrase and the note holds no pointer phrase (not even a different one)."""
    if not has_pointer(texts): return False
    return not POINTER.search(note)

def check_missing_phrase(texts, note):
    """Check 1b: every pointer phrase of the thoughts must stand in the note too (stricter: ' the latter' may not turn into
    another pointer, and 'respectively' may not vanish)."""
    ph = [m.group(0).lower() for t in texts for m in POINTER.finditer(t)]
    if not ph: return False
    low = note.lower()
    return any(p not in low for p in ph)

def overlap(text, note):
    a = content_words(text)
    if not a: return 1.0
    return len(a & content_words(note)) / len(a)

def check_overlap(texts, note, pct):
    """Check 2: the sentence with the pointer and the sentence before it share less than pct % of their content words with the
    note (the pointer sentence and its predecessor are looked at together)."""
    ps = pointer_sentences(texts)
    if not ps: return False
    for s, before in ps:
        both = s + " " + (before or "")
        if overlap(both, note) * 100 < pct: return True
    return False

def check_orcount(texts, note):
    """Check 3 (the user's shape): every ' or not' of the thoughts must stand in the note."""
    return len(re.findall(r"\bor not\b", " ".join(texts), re.I)) > len(re.findall(r"\bor not\b", note, re.I))
