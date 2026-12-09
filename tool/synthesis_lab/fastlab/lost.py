"""lost.py <out name> [tune|all] -- writes out/<name>/_lost.json: every marked fact the checker counts as lost, with
the thought it comes from and the note that holds the thought, for a reader (a judge) to decide whether it is really
missing, changed, or only reworded."""
import json, os, sys
from core import *
sys.path.insert(0, os.path.join(REPO, "tool", "synthesis_lab"))
from labtext import has_fact

def lost_items(name, split="tune"):
    S = sessions(); held = set(json.load(open(CORPUS + "/split.json"))["held"]); items = []
    for sid, s in S.items():
        if split == "tune" and sid in held: continue
        p = os.path.join(OUT, name, sid + ".json")
        if not os.path.exists(p): continue
        notes = json.load(open(p))["notes"]; th = {t["n"]: t["text"] for t in s["thoughts"]}
        for f in s.get("facts", []):
            own = [n for n in notes if f["n"] in n["thoughts"]]
            if not own or any(has_fact(n["text"], sp) for n in notes for sp in f["any"]): continue
            items.append({"item": len(items) + 1, "session": sid, "fact": f["any"], "thought": th[f["n"]],
                          "note": "\n\n".join(n["text"] for n in own)})
    return items

if __name__ == "__main__":
    name = sys.argv[1]; items = lost_items(name, sys.argv[2] if len(sys.argv) > 2 else "tune")
    json.dump(items, open(os.path.join(OUT, name, "_lost.json"), "w"), ensure_ascii=False, indent=1)
    print(name, len(items), "lost facts written")
