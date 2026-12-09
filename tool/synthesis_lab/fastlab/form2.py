"""form2.py <out name> ... -- shape of notes in the checklist form (title, opening sentences, points, "**To do**" with
"- [ ] " tasks): how many notes have each part and how often the form is broken."""
import json, glob, os, re, sys, collections
from core import OUT

def parse(text):
    """(title, opening lines, points, tasks, problems)."""
    lines = [l.rstrip() for l in text.strip().split("\n")]
    problems = []; title = None
    if lines and re.fullmatch(r"\*\*[^*]+\*\*", lines[0].strip()): title = lines[0].strip()[2:-2]; lines = lines[1:]
    else: problems.append("no title line")
    opening, points, tasks = [], [], []; in_todo = False
    for l in lines:
        s = l.strip()
        if not s: continue
        if s == "**To do**":
            if in_todo: problems.append("two To do headings")
            in_todo = True; continue
        if s.startswith("**") or s.startswith("#"): problems.append("other heading: " + s[:40]); continue
        if re.match(r"- \[[ xX]\] ", s):
            if not in_todo: problems.append("task outside To do")
            tasks.append(s[6:]); continue
        if s.startswith("- "):
            if in_todo: problems.append("plain point under To do")
            points.append(s[2:]); continue
        if in_todo: problems.append("text under To do")
        elif points: problems.append("text after the points")
        opening.append(s)
    if in_todo and not tasks: problems.append("empty To do")
    return title, opening, points, tasks, problems

def shape(name):
    c = collections.Counter(); n = 0; npts = 0; ntasks = 0; long_pts = 0; words = collections.Counter(); bad = collections.Counter()
    for f in sorted(glob.glob(os.path.join(OUT, name, "*.json"))):
        if os.path.basename(f).startswith("_"): continue
        for note in json.load(open(f))["notes"]:
            n += 1; title, opening, points, tasks, problems = parse(note["text"])
            c["opening"] += bool(opening); c["points"] += bool(points); c["tasks"] += bool(tasks); c["broken"] += bool(problems)
            c["only tasks"] += bool(tasks and not opening and not points)
            for p in problems: bad[p.split(":")[0]] += 1
            npts += len(points); ntasks += len(tasks)
            long_pts += sum(len(re.findall(r"[.!?](\s|$)", p)) > 2 for p in points + tasks)
            words["opening"] += sum(len(x.split()) for x in opening); words["points"] += sum(len(x.split()) for x in points); words["tasks"] += sum(len(x.split()) for x in tasks)
    tot = max(sum(words.values()), 1)
    return ("%-16s notes %d | with opening %d, with points %d, with tasks %d, only tasks %d | points %d, tasks %d, over two sentences %.1f%% | "
            "words: opening %.0f%%, points %.0f%%, tasks %.0f%% | form broken in %d notes %s") % (
        name, n, c["opening"], c["points"], c["tasks"], c["only tasks"], npts, ntasks, 100.0 * long_pts / max(npts + ntasks, 1),
        100.0 * words["opening"] / tot, 100.0 * words["points"] / tot, 100.0 * words["tasks"] / tot, c["broken"], dict(bad))

if __name__ == "__main__":
    for n in sys.argv[1:]: print(shape(n))
