#!/bin/bash
cd /home/nate/codex/flashnext
M=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
run() {
	tag=$1; dev=$2; blocks=$3; shift 3
	flock --close nv25.lock env MODEL=$M VOCAB=248320 BUDGET=32 PROBE_BLOCKS=$blocks HOME=$PWD/fence/home-fn4 "$@" timeout 900 fence/after-pb-target/release/recipe run bench-ids.rs --cfg stored --device $dev > fence/fn4b-$tag.out 2> fence/fn4b-$tag.err
	echo "$tag blocks=$blocks dev=$dev exit=$? $(rg -o "split=\[[^]]*\]|pp_tok_s=[0-9.]+ tg_tok_s=[0-9.]+|panicked.{0,200}" fence/fn4b-$tag.err | tr "\n" " ") ids=$(rg -o "ids=.*" fence/fn4b-$tag.err | tr -d " " | md5sum | cut -c1-10)" >> fence/fn4b-summary.txt
}
run b1 nv2 1
run b2 nv2 2
run b3 nv2 3
run b4again nv2 4
run tr1 nv2 4 RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..100000 RECIPE_TRACE_PATH=$PWD/fence/fn4b-tr1.trace
run tr4 nv2.nv3.nv4.nv5 4 RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..100000 RECIPE_TRACE_PATH=$PWD/fence/fn4b-tr4.trace
echo done >> fence/fn4b-summary.txt
