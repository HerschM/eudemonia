#!/usr/bin/env bash
# bench_model.sh: measure one model file on the synthesis benchmark and add one row to results.tsv.
#
# Usage (from anywhere inside the repository):
#   tool/synthesis_lab/benchmark/bench_model.sh <model.gguf> [subset] [revision] [note]
#
#   model.gguf  the model file to load into llama-server (Homebrew, Metal)
#   subset      quick (default: the 53 tuning sessions of fastlab/quick_ids.txt) or
#               tune (the 174 tuning sessions for the filing; write.py leaves the str-
#               stress sessions out, so 171 for the writing). Anything else is refused:
#               the held-back sessions are never run by this script.
#   revision    where the file came from, recorded in the row (for example <repo>@<commit>)
#   note        free text recorded in the row (no tabs)
# BENCH_NAME=<name> in the environment replaces the file's own name in the row (for a local file
# whose name does not say what it is, such as models/eval/qwen3-4b.gguf).
#
# What it runs is the fast lab's whole path with the design the app ships for its larger model
# (../README.md Section 8): the filing (`file.py … q_same1 body=focus focusmin=150 order=all max=4
# lex=3 num=1 numfocus=1`), then the writing of the notes that filing made (`write.py … w_app6
# notes=file:<filing> checks=1 long=w_para2`), temperature 0, server settings
# `-c 8192 -ngl 99 --parallel 1 -t 2`. Each step is scored by check.py.
#
# One model server at a time: refuses to start while another llama-server runs.
# Logs and the lab's result files go to tool/synthesis_lab/out/ (git-ignored):
#   out/bench_logs/<run>/{server,file,write}.log, out/<run>_file/, out/<run>_write/
# The row is appended to results.tsv beside this script (columns: README.md beside it, Section 3).
# These are fast-lab figures (a newer llama.cpp on the GPU): exploration figures, comparable
# with each other, not with the runner on the app's own engine (../README.md Section 8).
set -euo pipefail

# The whole script is one function, so bash has read all of it before it runs anything: the file
# can then be edited while a run is in progress.
main() {
  MODEL=${1:?model file}; SUBSET=${2:-quick}; REV=${3:-unknown}; NOTE=${4:-}
  PORT=${PLAB_PORT:-8178}
  case "$SUBSET" in quick|tune) ;; *) echo "subset must be quick or tune (never the held-back sessions)" >&2; exit 2;; esac
  [ -f "$MODEL" ] || { echo "no such model: $MODEL" >&2; exit 2; }
  HERE=$(cd "$(dirname "$0")" && pwd)
  REPO=$(git -C "$HERE" rev-parse --show-toplevel)
  LAB="$REPO/tool/synthesis_lab/fastlab"
  RESULTS="$HERE/results.tsv"
  pgrep -x llama-server >/dev/null && { echo "another llama-server is running" >&2; exit 3; }
  # The quick list must hold tuning sessions only (it can stop doing so when split.json is rewritten).
  python3 -B - "$LAB/quick_ids.txt" "$REPO/tool/synthesis_lab/corpus/split.json" <<'PY' || exit 2
import json, sys
quick = set(open(sys.argv[1]).read().strip().split(","))
held = quick & set(json.load(open(sys.argv[2]))["held"])
if held:
    sys.exit("held-back sessions in quick_ids.txt, not running: " + ", ".join(sorted(held)))
PY

  # The benchmark's inputs as they are in this checkout: the git id of the corpus folder, with a
  # plus sign when it has uncommitted changes.
  CORPUS=$(git -C "$REPO" rev-parse --short HEAD:tool/synthesis_lab/corpus)
  [ -z "$(git -C "$REPO" status --porcelain -- tool/synthesis_lab/corpus tool/synthesis_lab/fastlab/quick_ids.txt)" ] || CORPUS="$CORPUS+"

  NAME=${BENCH_NAME:-$(basename "$MODEL" .gguf)}
  RUN="bench_${NAME}_${SUBSET}_$(date +%Y%m%d_%H%M%S)"
  LOG="$REPO/tool/synthesis_lab/out/bench_logs/$RUN"; mkdir -p "$LOG"
  export PLAB_PORT=$PORT

  llama-server -m "$MODEL" --host 127.0.0.1 --port "$PORT" -c 8192 -ngl 99 --parallel 1 -t 2 \
    > "$LOG/server.log" 2>&1 &
  SP=$!
  trap 'kill $SP 2>/dev/null; wait $SP 2>/dev/null || true' EXIT
  until curl -s "http://127.0.0.1:$PORT/health" | grep -q ok; do
    kill -0 $SP 2>/dev/null || { echo "server did not start, see $LOG/server.log" >&2; exit 4; }
    sleep 2
  done

  cd "$LAB"
  t0=$(date +%s)
  python3 -B file.py "${RUN}_file" q_same1 "$SUBSET" body=focus focusmin=150 order=all max=4 lex=3 num=1 numfocus=1 > "$LOG/file.log" 2>&1
  t1=$(date +%s)
  python3 -B write.py "${RUN}_write" w_app6 "$SUBSET" "notes=file:${RUN}_file" checks=1 long=w_para2 > "$LOG/write.log" 2>&1
  t2=$(date +%s)

  MB=$(( $(stat -f%z "$MODEL" 2>/dev/null || stat -c%s "$MODEL") / 1000000 ))
  VER=$(llama-server --version 2>&1 | grep -m1 '^version' || true)
  python3 -B "$HERE/row.py" "$LOG" "$RESULTS" \
    "$(date +%F)" "$NAME" "$MB" "$REV" "$SUBSET" "$CORPUS" "$VER" "$((t1-t0))" "$((t2-t1))" "$NOTE"
}

main "$@"
