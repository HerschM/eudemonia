"""A correction given by a later thought ("Thursday at 3, not 2"; "it is 75 people, not 90") when the old value still stands
in another line of the note: the old value there is replaced by the new one and ", not <old>" is taken off the correcting
line. Only numbers (with their endings) and weekdays, and only when the old value stands beside the same word as the new one
("at 2" / "at 3"; "90 people" / "75 people"), so that another, unrelated number is never touched."""
import re
DAY = r"(?:Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day"
NUM = r"[£$€₹]?\d(?:[\d,.:]*\d)?(?:st|nd|rd|th|%|am|pm|mm|cm|k)?"
VAL = r"(?:%s|%s)" % (NUM, DAY)
PAIR = re.compile(r"(?:(?P<before>[A-Za-z]+) )?(?P<x>%s)(?P<mid>(?: [A-Za-z]+){0,2}?), not (?:the |at |on )?(?P<y>%s)(?![\d,.:]*\d)" % (VAL, VAL))

def _occurrences(line, y):
    return [m for m in re.finditer(r"(?<![\w.,:£$€₹])%s(?![\d]|[,.:]\d|\w)" % re.escape(y), line)]

def apply_later_corrections(note):
    lines = note.split("\n"); changed = False
    for i, line in enumerate(lines):
        for m in list(PAIR.finditer(line)):
            x, y = m.group("x"), m.group("y")
            if x.lower() == y.lower(): continue
            before = (m.group("before") or "").lower(); after = (m.group("mid") or "").strip().split(" ")[0].lower()
            fixed = False
            for j, other in enumerate(lines):
                if j == i: continue
                for o in reversed(_occurrences(other, y)):
                    b = re.search(r"([A-Za-z]+) $", other[:o.start()]); a = re.match(r" ([A-Za-z]+)", other[o.end():])
                    if (before and b and b.group(1).lower() == before) or (after and a and a.group(1).lower() == after):
                        other = other[:o.start()] + x + other[o.end():]; fixed = True
                lines[j] = other
            if fixed:
                lines[i] = lines[i].replace(m.group(0), m.group(0)[:m.group(0).index(", not ")], 1); changed = True
    return "\n".join(lines) if changed else note
