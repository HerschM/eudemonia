"""Shared helpers of the fast lab: the model server (llama-server on PLAB_PORT, default 8178), the corpus, scoring through check.py. See ../README.md section 8."""
import glob
import json
import os
import subprocess
import urllib.request

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
CORPUS = REPO + "/tool/synthesis_lab/corpus"
OUT = REPO + "/tool/synthesis_lab/out"
LAB = os.path.dirname(os.path.abspath(__file__))
PORT = int(os.environ.get("PLAB_PORT", "8178"))


def wrap(system, user):
    return ("<|im_start|>system\n%s<|im_end|>\n<|im_start|>user\n%s<|im_end|>\n<|im_start|>assistant\n"
            "<think>\n\n</think>\n\n" % (system, user))


def gen(prompt, grammar=None, n=24, probs=0, stop=None):
    body = {"prompt": prompt, "temperature": 0, "n_predict": n, "cache_prompt": True,
            "stop": stop or ["<|im_end|>"]}
    if grammar:
        body["grammar"] = grammar
    if probs:
        body["n_probs"] = probs
    req = urllib.request.Request("http://127.0.0.1:%d/completion" % PORT, json.dumps(body).encode(),
                                 {"Content-Type": "application/json"})
    r = json.load(urllib.request.urlopen(req, timeout=600))
    if probs:
        return r["content"], r.get("completion_probabilities")
    return r["content"]


def esc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"')


def sessions():
    out = {}
    for p in sorted(glob.glob(CORPUS + "/sessions/*.json")):
        for s in json.load(open(p)):
            out[s["id"]] = s
    return out


def speakers():
    return json.load(open(CORPUS + "/speakers.json"))


def quick_ids():
    return open(LAB + "/quick_ids.txt").read().strip().split(",")


def cut(text, words):
    w = " ".join(text.split()).split(" ")
    return " ".join(w) if len(w) <= words else " ".join(w[:words]) + "…"


def write_result(name, sid, notes, turns=0):
    """notes: list of {"name", "folder", "thoughts"}"""
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    res = {"id": sid, "mode": "once", "profile": "qwen3_4b", "model": "qwen3-4b.gguf", "runs": [],
           "notes": [{"key": "S%d" % (i + 1), "folder": n.get("folder", ""), "style": "organised",
                      "name": n.get("name", ""), "thoughts": n["thoughts"], "text": "",
                      "createdInRun": 1, "lastWrittenInRun": 1} for i, n in enumerate(notes)],
           "unfiled": [], "unwritten": [], "seconds": 0, "turnCount": turns}
    json.dump(res, open(os.path.join(d, sid + ".json"), "w"), ensure_ascii=False, indent=1)


def score(name, grep=True):
    out = subprocess.run(["python3", "-B", REPO + "/tool/synthesis_lab/check.py", "--run", os.path.join(OUT, name)],
                         capture_output=True, text=True, cwd=REPO).stdout
    keep = ("Sessions scored", "Folder accuracy", "Kept together", "Kept apart", "Pair agreement", "Mixed notes", "Labels split")
    return "\n".join(l for l in out.splitlines() if not grep or any(k in l for k in keep))
