#!/usr/bin/env bash
v=$1
D=/home/nate/codex/flashnext/988
cd /home/nate/codex/flashnext
export MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf IDS="$(cat ab/qwen2.ids)" BUDGET=24
unset PROBE_BLOCKS VOCAB
export RECIPE_TRACE=1 RECIPE_TRACE_PATH=$D/q$v.trace
timeout 600 nice -n 10 taskset -c 4-11 $D/$v/target/release/recipe run bench-ids.rs --cfg stored --device nv1 > $D/q$v.out 2> $D/q$v.err
echo exit $?
