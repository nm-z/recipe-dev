#!/bin/bash
cd /home/nate/codex/flashnext
M=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
run() {
	tag=$1; dev=$2; shift 2
	flock --close nv1.lock flock --close nv25.lock env MODEL=$M VOCAB=248320 BUDGET=32 PROBE_BLOCKS=4 HOME=$PWD/fence/home-fn4 "$@" timeout 300 fence/after-pb-target/release/recipe run bench-ids.rs --cfg stored --device $dev > fence/fn4c-$tag.out 2> fence/fn4c-$tag.err
	echo "$tag dev=$dev exit=$? $(rg -o "split=\[[^]]*\]|pp_tok_s=[0-9.]+ tg_tok_s=[0-9.]+|panicked.{0,200}|no tensor split.{0,200}" fence/fn4c-$tag.err | tr "\n" " ") ids=$(rg -o "ids=.*" fence/fn4c-$tag.err | tr -d " " | md5sum | cut -c1-10)" >> fence/fn4c-summary.txt
}
run d1 nv1
run d2 nv1.nv2
run d4 nv1.nv2.nv3.nv5
run d4tr nv1.nv2.nv3.nv5 RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..100000 RECIPE_TRACE_PATH=$PWD/fence/fn4c-d4.trace
echo done >> fence/fn4c-summary.txt
