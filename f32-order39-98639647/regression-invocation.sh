#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/f32-order39
base=/home/nate/codex/asm-port/recipe-lead/m05-fixed-20261001T1004Z
for f in qwen.s qwen_model.s qwen_step.s qwen_weights.s qwen_layout.inc weights.s gguf.s sys.s fmt.s heap.s ptx_transformer.s ptx_attention.s rope.s; do cp "$base/src/$f" src/; done
cp "$base/tests/check_qwen_decode.rs" tests/
cp "$base/prompt.ids" "$base/qwen-expected.ids" .
run() {
 local want=$1 label=$2 result
 shift 2
 printf '%q ' "$@" >> regression-commands.txt
 printf '\n' >> regression-commands.txt
 if "$@" > "$label.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" > "$label.exit"
 cat "$label.log"
 test "$result" -eq "$want"
}
run 0 decode-build make build/check-qwen-decode
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
printf 'CUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nEXPECTED_GPU_UUID=%s\n' "$CUDA_DEVICE_ORDER" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID" > regression-environment.txt
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -x 9
run 0 portable-positive ./build/check-f32-order
run 1 portable-old-reduction ./build/check-f32-order --old-reduction
run 0 legacy ./build/check-legacy-matvec
run 0 decode ./build/check-qwen-decode /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf prompt.ids qwen-expected.ids
flock -u 9
sha256sum Makefile src/* tests/*.rs tests/fixtures/f32-order/* build/* case/* *.rs *.log *.exit *.txt *.ids *.sh > tested-sha256.txt
