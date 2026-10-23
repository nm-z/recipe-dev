#!/usr/bin/env bash
set -euo pipefail
kind=$1
root=/home/nate/codex/flashnext/recipe-exch4
finish=$(TZ=America/Los_Angeles date -d '2026-09-30 23:54:40' +%s)
cd /home/nate/codex/flashnext
unset RECIPE_TRACE RECIPE_TRACE_PATH RECIPE_TRACE_NODES RECIPE_TEMPLATE_ROOT SPLIT
if [[ $kind == qwen ]]; then
	export MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
	export IDS="$(cat ab/qwen2.ids)" BUDGET=24
	unset PROBE_BLOCKS VOCAB
	devices=nv2.nv3
else
	export MODEL=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
	export VOCAB=248320 BUDGET=32 PROBE_BLOCKS=4
	unset IDS
	devices=nv2.nv3.nv5
fi
for variant in before after; do
	remaining=$(( finish - $(date +%s) ))
	(( remaining > 15 ))
	limit=$remaining
	(( limit > 900 )) && limit=900
	if [[ $variant == before ]]; then
		binary=/home/nate/codex/flashnext/recipe-exch4-target/release/recipe
		if [[ $kind == flash ]]; then label=fn3-untraced; else label=qwen-before; fi
	else
		binary=/home/nate/codex/flashnext/recipe-exch4-data-target/release/recipe
		label="$kind-after"
	fi
	mkdir -p "$root/$label"
	export HOME="$root/$label"
	TZ=America/Los_Angeles date '+%F %T %Z' > "$root/$kind-pair-$variant.start.txt"
	timeout --signal=TERM --kill-after=5s "$limit" nice -n 10 taskset -c 4-11 "$binary" run bench-ids.rs --cfg stored --device "$devices" > "$root/$label/stdout.log" 2> "$root/$label/stderr.log"
	cp "$root/$label/stderr.log" "$root/$kind-pair-$variant.log"
	TZ=America/Los_Angeles date '+%F %T %Z' > "$root/$kind-pair-$variant.end.txt"
done
