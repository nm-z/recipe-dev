#!/usr/bin/env bash
set -u
D=/home/nate/codex/asm-port/recipe-claude-readback-20261001
F=/home/nate/codex/asm-port/recipe-fuse
L=/home/nate/codex/asm-port/recipe-lead/m05-fixed-20261001T1004Z
cd $D/tree
date -Is > $D/start.txt
run() { local name=$1; shift; printf '%s\t' "$name" >> $D/commands.txt; printf '%q ' "$@" >> $D/commands.txt; echo >> $D/commands.txt; "$@" > $D/$name.log 2>&1; echo $? > $D/$name.exit; printf '%s exit=%s\n' "$name" "$(cat $D/$name.exit)" >> $D/summary.txt; }
run build make -j8 recipe
run version ./recipe
run tok-qwen ./recipe tokenize /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf /home/nate/codex/asm-port/data/wiki.test.raw 2000
run tok-flash ./recipe tokenize /home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf /home/nate/codex/asm-port/data/wiki.test.raw 2000
for m in qwen flash; do sed -n 's/^ids=//p' $D/tok-$m.log | tr -d ' ' > $D/tok-$m.ids; cmp $F/$m-reference.ids $D/tok-$m.ids; echo "tok-$m cmp_exit=$? ids=$(( $(tr -cd , < $D/tok-$m.ids | wc -c) + 1 )) last=$(tail -1 $D/tok-$m.log)" >> $D/summary.txt; done
run bpe make check-bpe
run weights make check-weights
run cuda-budget make check-cuda-budget
run matvec-bounds make check-matvec-bounds
run qk-f16-bounds make check-qk-f16-bounds
run q6-bounds make check-q6-bounds
run qwen-config make check-qwen-config MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
exec 9> /home/nate/codex/asm-port/nv4.lock
flock -x 9
date -Is > $D/lock-acquired.txt
for t in cuda legacy-matvec transformer attention q6 iq1 iq2 iq4 q5-q3 f16 f32-order quant-order; do run gpu-$t make check-$t EXPECTED_GPU_UUID=$EXPECTED_GPU_UUID; done
run qwen-model make check-qwen-model MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
run qwen-decode make check-qwen-decode MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf PROMPT_IDS=$L/prompt.ids EXPECTED_IDS=$L/qwen-expected.ids
flock -u 9
date -Is > $D/end.txt
echo DONE >> $D/summary.txt
