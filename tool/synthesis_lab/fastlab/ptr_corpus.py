"""Writes a cases file (same format as ptr_cases.json) with every gold group of the corpus (corpus/sessions, a group = the thoughts
marked as one note) that contains a pointer phrase: the sessions on which a request addition would change the request, the
regression set of real texts.   python3 ptr_corpus.py OUT.json [max_words]"""
import json
import sys
import core
import ptr_lib as P

out = sys.argv[1]; maxw = int(sys.argv[2]) if len(sys.argv) > 2 else 400
cases = []
for sid, s in core.sessions().items():
    d = {}
    for t in s["thoughts"]: d.setdefault(t["note"][0], []).append(t["text"])
    for k, texts in d.items():
        if P.has_pointer(texts) and sum(len(t.split()) for t in texts) <= maxw:
            cases.append({"id": "%s:%s" % (sid, k), "kind": "corpus group", "pointer": ", ".join(m.group(0) for t in texts for m in P.POINTER.finditer(t)),
                          "texts": texts, "truth": "regression: any pointer phrase is incidental or already clear; the note must not get worse"})
json.dump(cases, open(out, "w"), indent=1, ensure_ascii=False)
print(len(cases), "groups")
