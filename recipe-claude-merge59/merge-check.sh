#!/usr/bin/env bash
set -u
D=/home/nate/codex/asm-port/recipe-claude-merge59
L=/home/nate/codex/asm-port/recipe-lead/m05-fixed-20261001T1004Z
Q=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
cd $D/tree
run() { local name=$1; shift; "$@" > $D/$name.log 2>&1; local r=$?; printf '%s exit=%s %s\n' "$name" "$r" "$(date +%T)" >> $D/summary.txt; }
run build make -j8 recipe
run transformer-fixtures make check-transformer-fixtures
run rope-table make check-rope-table
run qwen-step make check-qwen-step
run bpe make check-bpe
run weights make check-weights
run cuda-budget make check-cuda-budget
run matvec-bounds make check-matvec-bounds
run qk-f16-bounds make check-qk-f16-bounds
run q6-bounds make check-q6-bounds
run qwen-config make check-qwen-config MODEL=$Q
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
exec 9> /home/nate/codex/asm-port/nv4.lock
flock -x 9
for t in transformer-recipe transformer attention cuda legacy-matvec q6 iq1 iq2 iq4 q5-q3 f16 f32-order quant-order; do run gpu-$t make check-$t EXPECTED_GPU_UUID=$EXPECTED_GPU_UUID; done
run qwen-model make check-qwen-model MODEL=$Q
run qwen-decode make check-qwen-decode MODEL=$Q PROMPT_IDS=$L/prompt.ids EXPECTED_IDS=$L/qwen-expected.ids
flock -u 9
echo DONE >> $D/summary.txt
