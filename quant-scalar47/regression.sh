#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/quant-order
base=/home/nate/codex/asm-port/recipe-lead/m05-fixed-20261001T1004Z
for f in qwen.s qwen_model.s qwen_step.s qwen_weights.s qwen_layout.inc weights.s gguf.s sys.s fmt.s heap.s ptx_q6.s ptx_transformer.s ptx_attention.s rope.s; do cp "$base/src/$f" src/; done
cp "$base/tests/check_qwen_decode.rs" tests/
cp "$base/prompt.ids" "$base/qwen-expected.ids" .
run() {
 local want=$1 label=$2 result
 shift 2
 printf '%q ' "$@" >> commands.txt
 printf '\n' >> commands.txt
 if "$@" > "$label.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" > "$label.exit"
 cat "$label.log"
 test "$result" -eq "$want"
}
run 0 regression-build make build/check-qwen-decode check-matvec-bounds
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
printf 'CUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nEXPECTED_GPU_UUID=%s\n' "$CUDA_DEVICE_ORDER" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID" > environment.txt
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -x 9
for format in f32 q8 q4; do
 run 0 "$format-portable" ./build/check-f32-order "$format"
 run 1 "$format-old-reduction" ./build/check-f32-order "$format" --old-reduction
done
run 0 q4-positive ./build/check-cuda
run 1 q4-offset ./build/check-cuda --negative
run 1 q4-nibble ./build/check-cuda --negative-nibble
run 0 legacy ./build/check-legacy-matvec
run 0 decode ./build/check-qwen-decode /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf prompt.ids qwen-expected.ids
flock -u 9
