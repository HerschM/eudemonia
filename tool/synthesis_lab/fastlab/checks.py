"""The app's acceptance checks of a write reply (lib/features/synthesis/domain/synthesis_prompts.dart and
synthesis_engine.dart `_writeTurn`), ported for the fast lab. Values are those of the Qwen3 4B profile."""
import re
COMMON = set("that this with have will from they them then than what when where which would could should about there their been were into just also very really think because going still some more most much many only even like yeah okay well want need".split())
MIN_COVERAGE = 0.3; LONG_WORDS = 150; STRETCH_WORDS = 100; WRITE_LIMIT = 500; MIN_RATIO = 0.4; MAX_RATIO = 1.3

def content_words(text):
    return {w[:5] for w in re.findall(r"[a-z0-9]+", text.lower()) if (len(w) >= 4 or w.isdigit()) and w not in COMMON}

def coverage(thought, note):
    w = content_words(thought)
    return 1.0 if not w else len(w & content_words(note)) / len(w)

def thoughts_missing(note, thoughts):
    return [i + 1 for i, t in enumerate(thoughts) if len(content_words(t)) >= 4 and coverage(t, note) < MIN_COVERAGE]

def stretches(thought):
    w = thought.split(); count = max(1, min(len(w), round(len(w) / STRETCH_WORDS)))
    return [w[k * len(w) // count:(k + 1) * len(w) // count] for k in range(count)]

def long_missing(note, thoughts):
    def miss(ws):
        s = " ".join(ws); return len(content_words(s)) >= 4 and coverage(s, note) < MIN_COVERAGE
    return [i + 1 for i, t in enumerate(thoughts) if len(t.split()) >= LONG_WORDS and any(miss(s) for s in stretches(t))]

def problem(note, thoughts):
    """None when the reply passes; else (reason, left_something_out)."""
    n_in = sum(len(t.split()) for t in thoughts); out = len(note.split())
    if not note or out > MAX_RATIO * n_in + 30 or (n_in >= 30 and out < MIN_RATIO * n_in):
        return ("%d words written from %d" % (out, n_in), True)
    m = thoughts_missing(note, thoughts)
    if m: return ("leaves out thought(s) %s" % m, True)
    m = long_missing(note, thoughts)
    if m: return ("leaves out a stretch of thought(s) %s" % m, True)
    return None

def split_sentences(text, limit):
    parts = []; cur = []
    for s in re.split(r"(?<=[.!?])\s+", text):
        if cur and len(" ".join(cur + [s]).split()) > limit: parts.append(" ".join(cur)); cur = []
        cur.append(s)
    if cur: parts.append(" ".join(cur))
    return parts

def join(a, b):
    """The second piece without its title line, appended to the first."""
    lines = b.split("\n"); body = "\n".join(lines[1:]).strip() if lines and lines[0].startswith("**") else b
    return a.rstrip() + "\n\n" + body if a.rstrip().split("\n")[-1].startswith("- ") is False or not body.startswith("- ") else a.rstrip() + "\n" + body
