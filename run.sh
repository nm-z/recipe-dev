#!/usr/bin/env bash
set -u
v=$1; dev=$2
D=/home/nate/codex/flashnext/988
cd /home/nate/codex/flashnext
export MODEL=/mnt/models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf VOCAB=248320 BUDGET=32 PROBE_BLOCKS=4
unset IDS
export RECIPE_TRACE=1 RECIPE_TRACE_PATH=$D/$v.trace
timeout 900 nice -n 10 taskset -c 4-11 $D/$v/target/release/recipe run bench-ids.rs --cfg stored --device "$dev" > $D/$v.out 2> $D/$v.err
echo exit $?
