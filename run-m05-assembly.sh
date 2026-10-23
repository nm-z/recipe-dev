#!/usr/bin/env bash
set -u
root=/home/nate/codex/asm-port/recipe-lead
frozen=$root/m05-nv4-20261001T0915Z
proof=$root/m05-build-20261001T0920Z
mkdir -p "$proof"
cp -a "$frozen/src" "$frozen/tests" "$frozen/Makefile" "$proof/"
cd "$proof"
make build/check-qwen-model build/check-qwen-decode > build.log 2>&1
build_status=$?
printf '%s\n' "$build_status" > build.exit
if [ "$build_status" -ne 0 ]; then cat build.log; exit "$build_status"; fi
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4
export EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
model=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
cp "$frozen/proof/prompt.ids" "$frozen/proof/qwen-expected.ids" .
{
  date -Is
  printf 'cwd=%s\nCUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nEXPECTED_GPU_UUID=%s\n' "$PWD" "$CUDA_DEVICE_ORDER" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID"
  printf 'argv=./build/check-qwen-decode %s prompt.ids qwen-expected.ids\n' "$model"
  printf 'generation=greedy capacity=64 prompt_tokens=40 generated_ids=24 decode_steps=23\n'
} > invocation.txt
flock -x "$root/../nv4.lock" ./build/check-qwen-decode "$model" prompt.ids qwen-expected.ids > decode.log 2>&1
result=$?
printf '%s\n' "$result" > decode.exit
sha256sum Makefile src/* tests/* build/* prompt.ids qwen-expected.ids invocation.txt build.log build.exit decode.log decode.exit > tested-sha256.txt
cat decode.log
exit "$result"
