"""form.py <out name> ... -- shape of the notes of a write run: form per note, long points, words per point."""
import json, glob, os, re, sys, collections
from core import OUT
def shape(name):
    c = collections.Counter(); bl = []; big = 0; nb = 0; para_words = 0; words = 0
    for f in sorted(glob.glob(os.path.join(OUT, name, "*.json"))):
        if os.path.basename(f).startswith("_"): continue
        for n in json.load(open(f))["notes"]:
            body = [l.strip() for l in n["text"].split("\n")[1:] if l.strip()]
            heads = [l for l in body if l.startswith("**") or l.startswith("#")]
            body = [l for l in body if l not in heads]
            bul = [l for l in body if l.startswith("- ")]
            form = "points" if len(bul) == len(body) else "paragraphs" if not bul else "mixed"
            c[form] += 1; words += sum(len(l.split()) for l in body)
            if form != "points": para_words += sum(len(l.split()) for l in body if not l.startswith("- "))
            for b in bul:
                nb += 1; bl.append(len(b.split()) - 1)
                if len(re.findall(r"[.!?](\s|$)", b)) > 2: big += 1
    bl.sort()
    return "%-18s notes %s | points %d, over two sentences %.1f%%, words per point median %d p90 %d | words in paragraphs %.0f%%" % (
        name, dict(c), nb, 100.0 * big / max(nb, 1), bl[len(bl) // 2] if bl else 0, bl[int(len(bl) * .9)] if bl else 0, 100.0 * para_words / max(words, 1))
if __name__ == "__main__":
    for n in sys.argv[1:]: print(shape(n))
