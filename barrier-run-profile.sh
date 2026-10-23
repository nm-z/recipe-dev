#!/usr/bin/env bash
set -euo pipefail
variant=$1
model=$2
cutoff=$(date -d '2026-10-01 06:55:00 UTC' +%s)
remaining=$((cutoff - $(date +%s) - 15))
if (( remaining < 90 )); then exit 75; fi
cd /home/nate/codex/flashnext
export PATH=/usr/bin:/bin
case "$model" in
fn4)
	export MODEL=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf PROBE_BLOCKS=4 VOCAB=248320 BUDGET=32
	;;
q2)
	export MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf BUDGET=24
	export IDS
	IDS=$(cat ab/qwen2.ids)
	;;
esac
case "$variant" in
base-probe) binary=/home/nate/codex/flashnext/barrier-probe-target/release/recipe;;
a-probe) binary=/home/nate/codex/flashnext/barrier-a-probe-target/release/recipe;;
b-probe) binary=/home/nate/codex/flashnext/barrier-b-probe-target/release/recipe;;
base) binary=/home/nate/codex/flashnext/barrier-base-target/release/recipe;;
a) binary=/home/nate/codex/flashnext/barrier-a-target/release/recipe;;
b) binary=/home/nate/codex/flashnext/barrier-b-target/release/recipe;;
esac
if (( remaining > 240 )); then remaining=240; fi
timeout --signal=TERM --kill-after=5 "$remaining" "$binary" run bench-ids.rs --cfg stored --device nv2 > barrier-data/$variant-$model.out 2> barrier-data/$variant-$model.err
