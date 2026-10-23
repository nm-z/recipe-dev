#!/bin/bash
cd /home/nate/codex/flashnext/fence/after-pb
CARGO_TARGET_DIR=/home/nate/codex/flashnext/fence/after-pb-target nice -n 10 taskset -c 4-11 cargo build --release --lib --bin recipe > ../after-pb-build.log 2>&1 || { echo "build failed" >> ../fn4-summary.txt; exit 1; }
cd /home/nate/codex/flashnext
until rg -q "^done" fence/summary.txt 2>/dev/null; do sleep 15; pgrep -f "[f]ence/run.sh" >/dev/null || break; done
M=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
for d in nv2 nv2.nv3 nv2.nv3.nv4.nv5; do
	flock --close nv25.lock env MODEL=$M VOCAB=248320 BUDGET=32 PROBE_BLOCKS=4 HOME=$PWD/fence/home-fn4 timeout 900 fence/after-pb-target/release/recipe run bench-ids.rs --cfg stored --device $d > fence/fn4-$d.out 2> fence/fn4-$d.err
	echo "$d exit=$? $(rg -o "split=\[[^]]*\]|pp_tok_s=[0-9.]+ tg_tok_s=[0-9.]+|panicked.{0,200}" fence/fn4-$d.err | tr "\n" " ") ids=$(rg -o "ids=.*" fence/fn4-$d.err | tr -d " " | md5sum | cut -c1-10)" >> fence/fn4-summary.txt
done
echo done >> fence/fn4-summary.txt
