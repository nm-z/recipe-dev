#!/bin/bash
cd /home/nate/codex/flashnext
until rg -q "^done" fence/summary.txt 2>/dev/null; do sleep 15; pgrep -f "[f]ence/run.sh" >/dev/null || break; done
M=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
flock --close nv25.lock env MODEL=$M VOCAB=248320 BUDGET=32 HOME=$PWD/fence/home-fn timeout 1800 fence/after-target/release/recipe run bench-ids.rs --cfg stored --device nv2.nv3.nv4.nv5.nv6.nv7 > fence/fn-full.out 2> fence/fn-full.err
echo "fn-full exit=$? $(rg -o "split=\[[^]]*\]|pp_tok_s=[0-9.]+ tg_tok_s=[0-9.]+|panicked.{0,200}" fence/fn-full.err | tr "\n" " ")" >> fence/fn-summary.txt
