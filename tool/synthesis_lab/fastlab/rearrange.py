"""rearrange.py <from out> <to out> <module> -- applies a module's `arrange` to the notes of an earlier run without asking the
model again: the reply is rebuilt from the arranged note (title, every line as a point) and arranged anew. For changes that
are in code only."""
import importlib, json, glob, os, re, sys
from core import *
def raw_of(text):
    lines = [l for l in text.split("\n") if l.strip() and l.strip() != "**To do**"]
    if not lines or not lines[0].startswith("**") or not any(l.strip().startswith("- ") for l in lines[1:]): return None
    body = []
    for l in lines[1:]:
        l = l.strip(); m = re.match(r"- \[[ xX]\] (.*)$", l)
        body.append("- " + (m.group(1) if m else l[2:] if l.startswith("- ") else l))
    return lines[0] + "\n\n" + "\n".join(body)
if __name__ == "__main__":
    src, dst, mod = sys.argv[1:4]; W = importlib.import_module(mod); S = sessions(); n = c = 0
    os.makedirs(os.path.join(OUT, dst), exist_ok=True)
    for f in sorted(glob.glob(os.path.join(OUT, src, "*.json"))):
        if os.path.basename(f).startswith("_"): continue
        j = json.load(open(f)); th = {t["n"]: t["text"] for t in S[j["id"]]["thoughts"]}
        for note in j["notes"]:
            raw = note.get("raw") or raw_of(note["text"]); n += 1  # the stored reply when the run kept it
            if raw is None: continue
            M = W.module_for(note.get("folder")) if hasattr(W, "module_for") else W
            new = W.arrange(raw, [th[k] for k in note["thoughts"]]) if hasattr(W, "arrange") else raw
            c += new != note["text"]; note["text"] = new
        json.dump(j, open(os.path.join(OUT, dst, os.path.basename(f)), "w"), ensure_ascii=False, indent=1)
    print("%s -> %s: %d notes, %d changed" % (src, dst, n, c))
