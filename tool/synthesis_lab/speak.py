#!/usr/bin/env python3
"""Speaks the voice thoughts of the synthesis-lab corpus and writes down what the app's own speech model hears.

The invented thoughts of the corpus are typed the way a recogniser would write them, but they are
not recogniser output. This tool speaks a share of the voice thoughts with macOS voices (`say`) and
transcribes the audio with the model the app ships (Parakeet TDT 0.6b v2, int8, run by sherpa-onnx
with the options of tool/stt_model_lab/compare_stt.py), so that the test inputs get the form real
transcripts have: numbers, times and names as the model writes them, its punctuation, its mistakes.
It contains no user data and never touches a device.

Setup (once; the environment lives outside the repository, for example in a scratch folder):
  uv venv --python 3.12 <venv> && uv pip install --python <venv>/bin/python sherpa-onnx==1.13.8 numpy
  (1.13.8 = the version pinned by the app in pubspec.lock. The model folder
   models/eval/stt/parakeet-v2-int8 is git-ignored; see tool/stt_model_lab/compare_stt.py.)

Run:
  <venv>/bin/python tool/synthesis_lab/speak.py hear --out <dir> [--share 34] [--limit N]
      speaks and transcribes; writes <dir>/wav/*.wav and <dir>/heard.json; the corpus is not touched;
      running it again continues where it stopped
  python3 tool/synthesis_lab/speak.py apply --heard <dir>/heard.json [--dry-run]
      writes the transcripts into the session files (`said` keeps the original text) and lists the
      key facts that no longer occur; needs only the standard library (Python 3.9 is enough)
"""
import argparse
import difflib
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import wave
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.dont_write_bytecode = True  # no __pycache__ beside the lab files
sys.path.insert(0, str(HERE))
from labtext import has_phrase, norm, words  # noqa: E402

DEFAULT_CORPUS = "tool/synthesis_lab/corpus"
DEFAULT_MODEL = "models/eval/stt/parakeet-v2-int8"
DEFAULT_GROUPS = "everyday,messy_speech,facts,grouping,feelings,additions,traps"

THREADS = 4  # as tool/stt_model_lab/compare_stt.py
TAIL_PAD = 4800  # 300 ms of silence, as in lib/features/ai_processing/stt_engine.dart
RATE = 16000
LONG_AUDIO_S = 40  # the app cuts longer audio into segments; this tool does not

PREFERRED_VOICES = {
    "en_US": ["Samantha", "Alex"],
    "en_GB": ["Daniel", "Kate", "Serena", "Shelley (English (UK))", "Reed (English (UK))"],
    "en_IN": ["Rishi", "Aman", "Veena"],
    "en_AU": ["Karen", "Lee"],
}
# Voices that are effects or characters; used only when nothing natural is installed.
NOVELTY_VOICES = {
    "Bells", "Boing", "Bubbles", "Cellos", "Organ", "Bahh", "Jester", "Superstar", "Wobble",
    "Good News", "Bad News", "Albert", "Junior", "Ralph", "Fred", "Kathy",
    "Whisper", "Trinoids", "Zarvox",
}

SANE_MIN, SANE_MAX = 0.6, 1.5  # words heard / words said

# A name or term that the transcript turned into nothing but these words is gone (`March` heard as
# `much`); see `keeps_the_detail`.
COMMON_WORDS = set("""a an the and or but of to in on at for with by from up out as is it its be was were are am been
has have had do does did not no so if then than that this these those there their they them we us our you your i me
my he him his she her who what when where why how which will would can could should may might must just very much
many more most some any all one two got get go went like likes well also here now too only still even""".split())

_VOICE_LINE = re.compile(r"^(?P<name>.+?)\s+(?P<lang>[a-z]{2,3}_[A-Za-z0-9]+)\s+#")


# ---------------------------------------------------------------- shared helpers
def resolve(path):
    """A relative path is taken from the working directory when it exists there, else from the repository."""
    p = Path(path)
    if p.is_absolute() or p.exists():
        return p
    return REPO / p


def write_json(path, data):
    tmp = Path(str(path) + ".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp, path)


def load_session_files(corpus, only_names=None):
    """[(path, list of sessions)] of corpus/sessions/*.json, sorted; a file that does not parse is skipped."""
    files = sorted((corpus / "sessions").glob("*.json"))
    if only_names:
        wanted = {Path(n).name for n in only_names}
        missing = wanted - {f.name for f in files}
        if missing:
            raise SystemExit("No such session file in %s: %s" % (corpus / "sessions", ", ".join(sorted(missing))))
        files = [f for f in files if f.name in wanted]
    out = []
    for f in files:
        try:
            data = json.loads(f.read_text(encoding="utf-8"))
        except (OSError, ValueError) as e:
            print("WARNING: skipping %s (%s)" % (f.name, e), file=sys.stderr)
            continue
        if not isinstance(data, list):
            print("WARNING: skipping %s (not a JSON array)" % f.name, file=sys.stderr)
            continue
        out.append((f, data))
    return out


# ---------------------------------------------------------------- voices
def installed_voices():
    """{voice name: language code} from `say -v '?'`."""
    out = subprocess.run(["say", "-v", "?"], check=True, stdout=subprocess.PIPE, encoding="utf-8").stdout
    voices = {}
    for line in out.splitlines():
        m = _VOICE_LINE.match(line)
        if m:
            voices[m.group("name")] = m.group("lang")
    return voices


def pick_voices(accent, installed):
    """Up to two usable voices for an accent, the most natural first."""
    same = sorted(n for n, lang in installed.items() if lang == accent)
    picked = [n for n in PREFERRED_VOICES.get(accent, []) if n in same]
    if accent == "en_US" or not picked:
        rest = [n for n in same if n not in picked]
        picked += [n for n in rest if n not in NOVELTY_VOICES]
        picked += [n for n in rest if n in NOVELTY_VOICES]
    return picked[:2]


def assign_voices(speakers, installed):
    """{speaker: voice}. With two voices for an accent the speakers of that accent take them in turn, by sorted name."""
    by_accent = {}
    for name in sorted(speakers):
        by_accent.setdefault(speakers[name].get("accent", "en_US"), []).append(name)
    mapping = {}
    for accent, names in sorted(by_accent.items()):
        voices = pick_voices(accent, installed)
        if not voices:
            voices = pick_voices("en_US", installed)
            print("WARNING: no %s voice installed, using %s" % (accent, voices), file=sys.stderr)
        if not voices:
            raise SystemExit("No usable voice installed for %s (see `say -v '?'`)." % accent)
        for i, name in enumerate(names):
            mapping[name] = (voices[i % len(voices)], accent)
    return mapping


# ---------------------------------------------------------------- hear
def session_chosen(session_id, share):
    h = int(hashlib.sha1(("speak:" + session_id).encode()).hexdigest(), 16)
    return h % 100 < share


def build_recognizer(model_dir):
    import sherpa_onnx as so  # only here: `apply` must run without it
    names = ["encoder.int8.onnx", "decoder.int8.onnx", "joiner.int8.onnx", "tokens.txt"]
    missing = [n for n in names if not (model_dir / n).is_file()]
    if missing:
        raise SystemExit("Model folder %s lacks: %s" % (model_dir, ", ".join(missing)))
    return so.OfflineRecognizer.from_transducer(
        encoder=str(model_dir / "encoder.int8.onnx"),
        decoder=str(model_dir / "decoder.int8.onnx"),
        joiner=str(model_dir / "joiner.int8.onnx"),
        tokens=str(model_dir / "tokens.txt"), num_threads=THREADS, model_type="nemo_transducer",
        decoding_method="greedy_search")


def read_wav16(path):
    import numpy as np
    with wave.open(str(path), "rb") as w:
        if (w.getframerate(), w.getnchannels(), w.getsampwidth()) != (RATE, 1, 2):
            raise RuntimeError("%s is not 16 kHz mono 16-bit" % path)
        raw = w.readframes(w.getnframes())
    return np.frombuffer(raw, dtype="<i2").astype("float32") / 32768.0


def transcribe(rec, samples):
    import numpy as np
    padded = np.concatenate([samples, np.zeros(TAIL_PAD, dtype="float32")])
    stream = rec.create_stream()
    stream.accept_waveform(RATE, padded)
    rec.decode_stream(stream)
    return stream.result.text.strip()


def say_to_wav(voice, text, wav):
    # One argument, no shell; `--` so that a text starting with a dash is not read as an option.
    subprocess.run(["say", "-v", voice, "--data-format=LEI16@16000", "-o", str(wav), "--", text], check=True)


def pending_thoughts(args, speakers):
    """[(session id, thought, speaker)] of the thoughts to speak, in corpus order."""
    groups = {g.strip() for g in args.groups.split(",") if g.strip()}
    out = []
    seen = set()
    for _path, sessions in load_session_files(resolve(args.corpus), args.files):
        for s in sessions:
            sid = s.get("id", "")
            if s.get("group") not in groups or not session_chosen(sid, args.share) or sid in seen:
                continue
            seen.add(sid)
            if s.get("speaker") not in speakers:
                print("WARNING: session %s has an unknown speaker %r, skipped" % (sid, s.get("speaker")),
                      file=sys.stderr)
                continue
            for t in s.get("thoughts", []):
                if t.get("kind") != "voice" or words(t.get("text", "")) > args.max_words:
                    continue
                if "said" in t:  # already a transcript
                    continue
                out.append((sid, t, s["speaker"]))
    return out


def cmd_hear(args):
    corpus = resolve(args.corpus)
    speakers = json.loads((corpus / "speakers.json").read_text(encoding="utf-8"))
    out_dir = Path(args.out)
    heard_path = out_dir / "heard.json"
    records = json.loads(heard_path.read_text(encoding="utf-8")) if heard_path.exists() else []
    done = {(r["id"], r["n"]) for r in records}

    mapping = assign_voices(speakers, installed_voices())
    print("Voices:")
    for name in sorted(mapping):
        print("  %-8s %s -> %s" % (name, mapping[name][1], mapping[name][0]))

    todo = [(sid, t, sp) for sid, t, sp in pending_thoughts(args, speakers) if (sid, t["n"]) not in done]
    if args.limit is not None:
        todo = todo[:args.limit]
    print("%d thoughts to speak (%d already in %s)." % (len(todo), len(done), heard_path))
    if not todo:
        return report_hear(records, 0, 0.0)

    (out_dir / "wav").mkdir(parents=True, exist_ok=True)
    rec = build_recognizer(resolve(args.model_dir))
    started = time.time()
    new = 0
    try:
        for i, (sid, t, speaker) in enumerate(todo, 1):
            voice = mapping[speaker][0]
            wav = out_dir / "wav" / ("%s_%d.wav" % (sid, t["n"]))
            say_to_wav(voice, t["text"], wav)
            samples = read_wav16(wav)
            seconds = len(samples) / RATE
            if seconds > LONG_AUDIO_S:
                print("WARNING: %s thought %d lasts %.0f s; the app would cut it into segments"
                      % (sid, t["n"], seconds), file=sys.stderr)
            records.append({"id": sid, "n": t["n"], "voice": voice, "seconds": round(seconds, 2),
                            "said": t["text"], "heard": transcribe(rec, samples)})
            new += 1
            if i % 10 == 0:
                write_json(heard_path, records)
            if i % 25 == 0:
                print("  %d/%d  %s thought %d  (%.1f s of work per thought)"
                      % (i, len(todo), sid, t["n"], (time.time() - started) / i), flush=True)
    finally:
        write_json(heard_path, records)
    report_hear(records, new, time.time() - started)


def report_hear(records, new, elapsed):
    minutes = sum(r["seconds"] for r in records) / 60.0
    differ = sum(1 for r in records if norm(r["heard"]) != norm(r["said"]))
    share = 100.0 * differ / len(records) if records else 0.0
    print("%d thoughts in heard.json (%d new in this run, %.0f s of work), %.1f minutes of audio, "
          "%.0f%% differ from the corpus text after norm." % (len(records), new, elapsed, minutes, share))


# ---------------------------------------------------------------- apply
def with_said(thought, heard, said):
    """The thought with `text` replaced and `said` right after it; the other fields keep their order."""
    out = {}
    for key, value in thought.items():
        if key == "said":
            continue
        out[key] = heard if key == "text" else value
        if key == "text":
            out["said"] = said
    return out


def spellings_text(spellings):
    return " / ".join(spellings)


def cmd_apply(args):
    corpus = resolve(args.corpus)
    records = json.loads(Path(args.heard).read_text(encoding="utf-8"))

    index = {}  # session id -> (file, sessions of that file, session)
    for path, sessions in load_session_files(corpus):
        for s in sessions:
            index.setdefault(s.get("id"), (path, sessions, s))

    changed_files = {}
    applied = {}  # (session id, n) -> (said, heard)
    not_applied = []
    kept = 0
    for r in records:
        sid, n, said, heard = r["id"], r["n"], r["said"], r["heard"].strip()
        entry = index.get(sid)
        slot = None
        if entry:
            thoughts = entry[2].get("thoughts", [])
            slot = next((i for i, t in enumerate(thoughts) if t.get("n") == n), None)
        if slot is None:
            not_applied.append("%s thought %d: not in the corpus" % (sid, n))
            continue
        path, sessions, session = entry
        thought = session["thoughts"][slot]
        if "said" in thought:
            kept += 1
            continue
        if thought.get("text") != said:
            not_applied.append("%s thought %d: the corpus text changed since it was spoken | said: %s"
                               % (sid, n, said))
            continue
        ratio = words(heard) / float(words(said)) if words(said) else 0.0
        if not heard or not SANE_MIN <= ratio <= SANE_MAX:
            not_applied.append("%s thought %d: not sane (%d words heard for %d said) | said: %s | heard: %s"
                               % (sid, n, words(heard), words(said), said, heard))
            continue
        session["thoughts"][slot] = with_said(thought, heard, said)
        applied[(sid, n)] = (said, heard)
        changed_files[path] = sessions
        if args.dry_run:
            print("CHANGE %s thought %d\n  said:  %s\n  heard: %s" % (sid, n, said, heard))

    print("%d thoughts %s, %d already had `said`, %d not applied."
          % (len(applied), "would change" if args.dry_run else "changed", kept, len(not_applied)))
    for line in not_applied:
        print("NOT APPLIED " + line)

    lost = 0
    for sid in sorted({sid for sid, _n in applied}):
        session = index[sid][2]
        by_n = {t.get("n"): t for t in session["thoughts"]}
        for fact in session.get("facts", []):
            n = fact.get("n")
            spellings = fact.get("any") or []
            if (sid, n) not in applied or not spellings:
                continue
            if not any(has_phrase(by_n[n]["text"], sp) for sp in spellings):
                lost += 1
                said, heard = applied[(sid, n)]
                print("FACT %s thought %d: %s | said: %s | heard: %s" % (sid, n, spellings_text(spellings), said, heard))
    print("%d facts no longer occur in their thought." % lost)

    if args.dry_run:
        print("Dry run: nothing written.")
        return
    for path, sessions in sorted(changed_files.items()):
        write_json(path, sessions)
        print("wrote %s" % path)


# ---------------------------------------------------------------- refact
def _tokens(text):
    """The `norm` tokens of `text`, each with the index of the word it came from."""
    out = []
    for wi, word in enumerate(text.split()):
        for tok in norm(word).split():
            out.append((tok, wi))
    return out


def heard_spelling(said, heard, spellings):
    """What the transcript `heard` has where `said` had one of `spellings`: (said spelling, heard
    stretch), or None when nothing stands there.

    The words of both texts are aligned. Where a run of words was replaced by a run of the same
    length, each word is matched to the word in the same place.
    """
    said_toks, heard_toks = _tokens(said), _tokens(heard)
    a = [t for t, _ in said_toks]
    b = [t for t, _ in heard_toks]
    for sp in spellings:
        want = norm(sp).split()
        if not want:
            continue
        for i in range(len(a) - len(want) + 1):
            if a[i:i + len(want)] != want:
                continue
            j = i + len(want)
            picked = []
            for tag, i1, i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
                if i2 <= i or i1 >= j:
                    continue
                lo, hi = max(i, i1), min(j, i2)
                if tag == "equal" or (tag == "replace" and i2 - i1 == j2 - j1):
                    picked.extend(range(j1 + (lo - i1), j1 + (hi - i1)))
                elif tag == "replace":
                    picked.extend(range(j1, j2))
            if not picked or len(picked) > len(want) + 3:
                return None
            w1, w2 = heard_toks[min(picked)][1], heard_toks[max(picked)][1]
            surface = " ".join(heard.split()[w1:w2 + 1]).strip(" .,;:!?\"'()")
            surface = re.sub(r"^[A-Za-z]+(?=[$£€])", "", surface)  # nearly$140 -> $140
            return (sp, surface) if surface else None
    return None


def keeps_the_detail(said_spelling, heard_surface):
    """Whether the transcript's stretch still carries the detail: a number, a spelling close to
    the one said, or a name the model respelt. A name that became ordinary words (`Fenwick lot`
    heard as `fen we got`) is gone: no note can be asked to keep it.
    """
    if re.search(r"\d", heard_surface):
        return True
    if all(len(w) == 1 or w in COMMON_WORDS for w in norm(heard_surface).split()):
        return False
    if difflib.SequenceMatcher(None, norm(said_spelling), norm(heard_surface)).ratio() >= 0.6:
        return True
    heard_words = heard_surface.split()
    return any(w[:1].isupper() for w in heard_words) and len(heard_words) <= len(said_spelling.split()) + 1


def cmd_refact(args):
    """Give each fact of a transcribed thought the spelling the transcript has for it; drop a
    fact whose detail the transcript no longer carries."""
    corpus = resolve(args.corpus)
    added = dropped = 0
    for path, sessions in load_session_files(corpus, args.files):
        touched = False
        for s in sessions:
            by_n = {t.get("n"): t for t in s.get("thoughts", [])}
            kept_facts = []
            for fact in s.get("facts", []):
                t = by_n.get(fact.get("n"))
                spellings = fact.get("any") or []
                if t is None or "said" not in t or not spellings or any(has_phrase(t["text"], sp) for sp in spellings):
                    kept_facts.append(fact)
                    continue
                found = heard_spelling(t["said"], t["text"], spellings)
                if found and has_phrase(t["text"], found[1]) and keeps_the_detail(found[0], found[1]):
                    print("REFACT %s thought %s: %s -> %s" % (s["id"], fact["n"], spellings_text(spellings), found[1]))
                    fact["any"] = [found[1]] + spellings
                    kept_facts.append(fact)
                    added += 1
                else:
                    print("DROPPED %s thought %s: %s -> %s" % (s["id"], fact["n"], spellings_text(spellings),
                                                              found[1] if found else "(nothing)"))
                    dropped += 1
                touched = True
            s["facts"] = kept_facts
        if touched and not args.dry_run:
            write_json(path, sessions)
            print("wrote %s" % path)
    print("%d facts given the transcript's spelling, %d dropped because the transcript lost the detail%s."
          % (added, dropped, " (dry run: nothing written)" if args.dry_run else ""))


# ---------------------------------------------------------------- command line
def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)

    h = sub.add_parser("hear", help="speak the chosen voice thoughts and transcribe them")
    h.add_argument("--out", required=True, help="output folder (wav/ and heard.json)")
    h.add_argument("--corpus", default=DEFAULT_CORPUS)
    h.add_argument("--model-dir", default=DEFAULT_MODEL)
    h.add_argument("--share", type=int, default=34, help="percent of the sessions to choose (default 34)")
    h.add_argument("--groups", default=DEFAULT_GROUPS)
    h.add_argument("--max-words", type=int, default=60)
    h.add_argument("--files", nargs="+", help="only these session files (names inside corpus/sessions)")
    h.add_argument("--limit", type=int, help="speak at most N new thoughts in this run")
    h.set_defaults(func=cmd_hear)

    a = sub.add_parser("apply", help="write the transcripts into the session files")
    a.add_argument("--heard", required=True, help="heard.json written by `hear`")
    a.add_argument("--corpus", default=DEFAULT_CORPUS)
    a.add_argument("--dry-run", action="store_true", help="print what would change, write nothing")
    a.set_defaults(func=cmd_apply)

    f = sub.add_parser("refact", help="give facts of transcribed thoughts the transcript's spelling")
    f.add_argument("--corpus", default=DEFAULT_CORPUS)
    f.add_argument("--files", nargs="+", help="only these session files (names inside corpus/sessions)")
    f.add_argument("--dry-run", action="store_true", help="print what would change, write nothing")
    f.set_defaults(func=cmd_refact)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
