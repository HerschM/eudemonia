"""div.py <method> [key=value] -- can the model find where one recording moves from one matter to another?
Inputs: corpus/divided/*.json (thoughts with `parts` are the positives; the other thoughts of 40 words or more and a sample of
long single-matter thoughts of the tuning split are the negatives). Methods:
  pair   the same-matter question of the app, asked sentence by sentence: the part so far is the note, the next `win`
         sentences are the new thought; "other" starts a new part (win=1|2, default 2)
  pair2  pair win=1, then parts under minsent sentences / minpart words are joined to a neighbour, and each remaining cut
         is confirmed by asking the question of the whole parts (confirm=0 switches that off)
  cut    one turn per recording: numbered sentences, the reply is "one" or the numbers of the sentences that start a new matter
Prints, for positives, how many recordings are cut exactly right and how many of the true cuts are found; for negatives,
how many are (wrongly) cut. minwords=N: recordings shorter than N words are never examined (default 40)."""
import glob, hashlib, json, re, sys, time
from core import *
import q_same1

def sentences(text): return [s for s in re.split(r"(?<=[.?!])\s+", text.strip()) if s]

def load(minwords):
    pos, neg = [], []
    for p in sorted(glob.glob(CORPUS + "/divided/*.json")):
        for s in json.load(open(p)):
            for t in s["thoughts"]:
                sn = sentences(t["text"])
                if t.get("parts"):
                    cuts = []; k = 0
                    for part in t["parts"][:-1]:
                        k += len(sentences(part["text"])); cuts.append(k)
                    assert " ".join(x["text"] for x in t["parts"]) == t["text"], (s["id"], t["n"])
                    pos.append((s["id"], t["n"], sn, cuts))
                elif len(t["text"].split()) >= minwords and len(sn) >= 2:
                    neg.append((s["id"], t["n"], sn, []))
    held = set(json.load(open(CORPUS + "/split.json"))["held"]); pool = []
    for sid, s in sessions().items():
        if sid in held: continue
        for t in s["thoughts"]:
            sn = sentences(t["text"])
            if not t.get("also") and len(t["text"].split()) >= max(60, minwords) and len(sn) >= 3: pool.append((sid, t["n"], sn, []))
    pool.sort(key=lambda x: hashlib.sha1(("div:%s:%d" % (x[0], x[1])).encode()).hexdigest())
    return pos, neg + pool[:120]

GRAMMAR = 'root ::= "same" | "other"\n'
def pair(sn, opts):
    win = int(opts.get("win", 2)); cuts = []; seg = [sn[0]]; i = 1
    while i < len(sn):
        nxt = " ".join(sn[i:i + win])
        user = "Note: %s\nNew thought: %s\nAnswer:" % (cut(" ".join(seg), 70), nxt)
        r = gen(wrap(q_same1.SYSTEM, user), grammar=GRAMMAR, n=4).strip()
        if r == "other": cuts.append(i); seg = [sn[i]]
        else: seg.append(sn[i])
        i += 1
    return cuts

def ask(note, thought):
    user = "Note: %s\nNew thought: %s\nAnswer:" % (cut(note, 70), cut(thought, 150))
    return gen(wrap(q_same1.SYSTEM, user), grammar=GRAMMAR, n=4).strip()

def pair2(sn, opts):
    """Sentence by sentence as `pair win=1`, then two filters: a part must be at least `minsent` sentences and `minpart`
    words long (a shorter one joins the part before it, the first one the part after it), and every cut that is left
    must be confirmed by the question asked of the whole parts on both sides."""
    cuts = pair(sn, dict(opts, win=1)); minsent = int(opts.get("minsent", 2)); minpart = int(opts.get("minpart", 25))
    def parts(cs):
        b = [0] + cs + [len(sn)]; return [(b[i], b[i + 1]) for i in range(len(b) - 1)]
    def small(a, b): return b - a < minsent or len(" ".join(sn[a:b]).split()) < minpart
    changed = True
    while changed and cuts:
        changed = False
        for k, (a, b) in enumerate(parts(cuts)):
            if small(a, b):
                cuts.remove(a if k > 0 else b); changed = True; break
    if opts.get("confirm", "1") == "1":
        k = 0
        while k < len(cuts):
            ps = parts(cuts); a, b = ps[k]; c, d = ps[k + 1]
            if ask(" ".join(sn[a:b]), " ".join(sn[c:d])) == "same": cuts.pop(k)
            else: k += 1
    return cuts

CUT_SYSTEM = ("You read one spoken recording of one person, cut into numbered sentences. A recording is usually about one matter: one task, event, problem, plan, decision or feeling. "
 "Sometimes the speaker moves on to another matter in the same recording. Find where.\n"
 'Answer "one" when the whole recording is about one matter. Details, reasons, a remark in passing and a list of small errands said in one breath all belong to one matter.\n'
 "Otherwise answer with the number of the first sentence of each new matter, separated by commas. Coming back to an earlier matter also starts a new part.\n\n"
 "Example:\nSentences:\n1. So the quote for the Harlow kitchen came to four thousand two hundred.\n2. They want it done before Christmas, which is tight.\n3. Oh and the van, the MOT is due on the 12th.\n4. I need to book it in at Danny's this week.\nAnswer: 3\n\n"
 "Example:\nSentences:\n1. The gig is on the 14th and the set list is nearly done.\n2. Rhys can drive the van, which reminds me I still owe him for petrol, but anyway.\n3. We load in at five and sound check is at six.\nAnswer: one\n\n"
 "Example:\nSentences:\n1. I keep wondering whether I am any good at my job.\n2. Today's review did not help.\n3. Mum sounded tired on the phone.\n4. I should visit more often.\n5. Back to the review, I need to send Priya the numbers by Friday.\nAnswer: 3,5")
CUT_GRAMMAR = 'root ::= "one" | num ("," num)*\nnum ::= [1-9] [0-9]?\n'
def cutturn(sn, opts):
    user = "Sentences:\n" + "\n".join("%d. %s" % (i + 1, s) for i, s in enumerate(sn)) + "\nAnswer:"
    r = gen(wrap(CUT_SYSTEM, user), grammar=CUT_GRAMMAR, n=16).strip()
    if r == "one": return []
    return sorted({int(x) - 1 for x in r.split(",") if x.strip().isdigit() and 1 < int(x) <= len(sn)})

if __name__ == "__main__":
    method = sys.argv[1]; opts = dict(a.split("=", 1) for a in sys.argv[2:])
    f = {"pair": pair, "pair2": pair2, "cut": cutturn}[method]; pos, neg = load(int(opts.get("minwords", 40))); t0 = time.time()
    exact = found = true = extra = 0; wrong = []
    for sid, n, sn, cuts in pos:
        got = f(sn, opts); exact += got == cuts; found += len(set(got) & set(cuts)); true += len(cuts); extra += len(set(got) - set(cuts))
        if got != cuts: wrong.append((sid, n, cuts, got, len(sn)))
    negcut = 0; negq = 0
    for sid, n, sn, _ in neg:
        got = f(sn, opts); negcut += bool(got)
        if got: wrong.append((sid, n, [], got, len(sn)))
    print("%s %s: positives %d, cut exactly right %d (%.0f%%), true cuts found %d of %d, extra cuts %d | negatives %d, wrongly cut %d (%.0f%%) | %.0f s" % (
        method, opts, len(pos), exact, 100.0 * exact / max(len(pos), 1), found, true, extra, len(neg), negcut, 100.0 * negcut / max(len(neg), 1), time.time() - t0))
    json.dump(wrong, open(OUT + "/div_%s_wrong.json" % method, "w"), indent=1)
