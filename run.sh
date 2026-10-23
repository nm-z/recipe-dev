#!/bin/bash
cd /home/nate/codex/flashnext/fence
for b in before after; do (cd $b && CARGO_TARGET_DIR=/home/nate/codex/flashnext/fence/$b-target nice -n 10 ionice -c2 -n7 taskset -c 4-11 cargo build --release --lib --bin recipe > ../$b-build.log 2>&1) || { echo "$b build failed" >> summary.txt; exit 1; }; done
cd /home/nate/codex/flashnext
I=$(cat ab/qwen2.ids)
for r in 1 2 3; do for b in before after; do
	flock --close nv25.lock env MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf IDS=$I BUDGET=24 HOME=$PWD/fence/home-$b timeout 600 fence/$b-target/release/recipe run bench-ids.rs --cfg stored --device nv2.nv3 > fence/$b-$r.out 2> fence/$b-$r.err
	echo "$b run$r exit=$? $(rg -o "split=\[[^]]*\]|tg_tok_s=[0-9.]+" fence/$b-$r.err | tr "\n" " ") ids=$(rg -o "ids=.*" fence/$b-$r.err | tr -d " " | md5sum | cut -c1-10)" >> fence/summary.txt
done; done
echo done >> fence/summary.txt
