#!/usr/bin/env bash
set -euo pipefail
finish=$1
root=/home/nate/codex/flashnext/recipe-exch4
binary=/home/nate/codex/flashnext/recipe-exch4-target/release/recipe
[[ -x $binary ]]
cd /home/nate/codex/flashnext
export MODEL=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
export VOCAB=248320 BUDGET=32 PROBE_BLOCKS=4
unset IDS SPLIT RECIPE_TEMPLATE_ROOT RECIPE_TRACE RECIPE_TRACE_PATH RECIPE_TRACE_NODES
run() {
	label=$1
	devices=$2
	traced=$3
	remaining=$(( finish - $(date +%s) ))
	(( remaining > 15 ))
	limit=$remaining
	(( limit > 900 )) && limit=900
	mkdir -p "$root/$label"
	export HOME="$root/$label"
	if [[ $traced == 1 ]]; then
		export RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..100000 RECIPE_TRACE_PATH="$root/$label/trace.log"
	else
		unset RECIPE_TRACE RECIPE_TRACE_NODES RECIPE_TRACE_PATH
	fi
	TZ=America/Los_Angeles date '+%F %T %Z' > "$root/$label/start.txt"
	timeout --signal=TERM --kill-after=5s "$limit" nice -n 10 taskset -c 4-11 "$binary" run bench-ids.rs --cfg stored --device "$devices" > "$root/$label/stdout.log" 2> "$root/$label/stderr.log"
	TZ=America/Los_Angeles date '+%F %T %Z' > "$root/$label/end.txt"
	if [[ $traced == 1 ]]; then
		node /home/nate/codex/flashnext/recipe-exch4-phases.mjs "$root/$label" > "$root/$label/phase-summary.jsonl"
	fi
}
run fn3-untraced nv2.nv3.nv5 0
run fn3-phase nv2.nv3.nv5 1
run fn2-phase nv2.nv3 1
