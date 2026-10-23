#!/usr/bin/env bash
set -euo pipefail
variant=$1
label=$2
traced=${3:-0}
root=/home/nate/codex/flashnext/recipe-exch
mkdir -p "$root/$label"
cd /home/nate/codex/flashnext
export HOME="$root/$label"
export PATH=/data/toolchains/rust-arch-1.98.0:$PATH
export MODEL=${MODEL:-/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf}
export IDS="${IDS:-$(cat /home/nate/codex/flashnext/ab/qwen2.ids)}"
export BUDGET=${BUDGET:-24}
if [[ $variant == layer ]]; then export SPLIT=29,29; fi
export RECIPE_TEMPLATE_ROOT
RECIPE_TEMPLATE_ROOT=$(find "$root/$variant/release/build" -maxdepth 3 -name 'recipe-cpu-f32.ll' -printf '%h\n' | head -1)
if [[ $traced == 1 ]]; then
	export RECIPE_TRACE=1
	export RECIPE_TRACE_PATH="$root/$label/trace.log"
fi
"$root/$variant/release/recipe" run "${SCRIPT:-bench-ids.rs}" --cfg stored --device nv2.nv3 > "$root/$label/stdout.log" 2> "$root/$label/stderr.log"
