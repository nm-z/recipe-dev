#!/bin/bash
set -eu
candidate=/home/nate/codex/asm-port/recipe-lead/quant-unroll47
baseline=/home/nate/codex/asm-port/recipe-lead/f32-order39-98639647
proof=$candidate/paired
model=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
mkdir -p "$proof"
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
printf 'CUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nEXPECTED_GPU_UUID=%s\n' "$CUDA_DEVICE_ORDER" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID" >"$proof/environment.txt"
sha256sum "$baseline/build/check-qwen-decode" "$candidate/build/check-qwen-decode" "$model" "$candidate/prompt.ids" "$candidate/qwen-expected.ids" >"$proof/input-binary-sha256.txt"
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -x 9
for sample in A1 B1 B2 A2; do
 case "$sample" in A*) root=$baseline;; B*) root=$candidate;; esac
 date -Is >"$proof/$sample.time"
 nvidia-smi -i GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d --query-gpu=uuid,temperature.gpu,clocks.sm,clocks.mem,power.draw,utilization.gpu,memory.used --format=csv >"$proof/$sample.before.csv"
 printf '%q ' "$root/build/check-qwen-decode" "$model" "$candidate/prompt.ids" "$candidate/qwen-expected.ids" >"$proof/$sample.invocation"
 if "$root/build/check-qwen-decode" "$model" "$candidate/prompt.ids" "$candidate/qwen-expected.ids" >"$proof/$sample.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" >"$proof/$sample.exit"
 [ "$result" -eq 0 ] || exit "$result"
 nvidia-smi -i GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d --query-gpu=uuid,temperature.gpu,clocks.sm,clocks.mem,power.draw,utilization.gpu,memory.used --format=csv >"$proof/$sample.after.csv"
 printf 'sample=%s\n' "$sample"
 tail -n 2 "$proof/$sample.log"
done
flock -u 9
