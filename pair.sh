#!/bin/bash
# pair.sh NAME MODEL DEVICES CUDA VOCAB — recipe 256-token bench then llama-bench, same dies
cd /home/nate/codex/flashnext
(MODEL=$2 VOCAB=$5 BUDGET=256 HOME=$PWD/ab/$1 timeout 1200 tok/release/recipe run bench-ids.rs --cfg stored --device $3 > ab/$1-b.out 2> ab/$1-b.err); echo "$1 recipe exit=$? $(rg -o "split=\[[^]]*\]|pp_tok_s=[0-9.]+ tg_tok_s=[0-9.]+|panicked.{0,200}" ab/$1-b.err | tr "\n" " ")"
cd /home/nate/codex/qwen-topkfix-bin; CUDA_VISIBLE_DEVICES=$4 LD_LIBRARY_PATH=$PWD:/home/nate/codex/llama-ref-bin timeout 1200 ./llama-bench -m $2 -ngl 99 -sm layer -p 40 -n 256 -r 2 2>&1 | rg "pp40|tg256|error" | sed "s/^/$1 llama /"
