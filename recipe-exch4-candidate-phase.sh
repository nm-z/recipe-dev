#!/usr/bin/env bash
set -euo pipefail
root=/home/nate/codex/flashnext/recipe-exch4
finish=$(TZ=America/Los_Angeles date -d '2026-09-30 23:54:40' +%s)
remaining=$(( finish - $(date +%s) ))
(( remaining > 15 ))
cd /home/nate/codex/flashnext
mkdir -p "$root/fn3-data-phase"
export HOME="$root/fn3-data-phase"
export MODEL=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
export VOCAB=248320 BUDGET=32 PROBE_BLOCKS=4 RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..100000
export RECIPE_TRACE_PATH="$root/fn3-data-phase/trace.log"
unset IDS SPLIT RECIPE_TEMPLATE_ROOT
timeout --signal=TERM --kill-after=5s "$remaining" nice -n 10 taskset -c 4-11 /home/nate/codex/flashnext/recipe-exch4-final-target/release/recipe run bench-ids.rs --cfg stored --device nv2.nv3.nv5 > "$root/fn3-data-phase/stdout.log" 2> "$root/fn3-data-phase/stderr.log"
TZ=America/Los_Angeles date '+%F %T %Z' > "$root/fn3-data-phase/end.txt"
node /home/nate/codex/flashnext/recipe-exch4-phases.mjs "$root/fn3-data-phase" > "$root/fn3-data-phase/phase-summary.jsonl"
