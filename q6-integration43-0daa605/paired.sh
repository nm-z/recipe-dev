#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/q6-integration43-0daa605
mkdir paired
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -x 9
for sample in A1 B1 B2 A2; do
  case "$sample" in
    A*) binary=/home/nate/codex/asm-port/recipe-lead/quant-final47/build/check-qwen-decode ;;
    B*) binary=$PWD/build/check-qwen-decode ;;
  esac
  printf '%s %s %s %s\n' "$binary" /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf "$PWD/prompt.ids" "$PWD/qwen-expected.ids" > "paired/$sample.invocation"
  sha256sum "$binary" > "paired/$sample.binary-sha256.txt"
  nvidia-smi --query-gpu=uuid,memory.used,memory.free,temperature.gpu,clocks.sm --format=csv > "paired/$sample.before.csv"
  if "$binary" /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf "$PWD/prompt.ids" "$PWD/qwen-expected.ids" > "paired/$sample.log" 2>&1; then result=0; else result=$?; fi
  printf '%s\n' "$result" > "paired/$sample.exit"
  nvidia-smi --query-gpu=uuid,memory.used,memory.free,temperature.gpu,clocks.sm --format=csv > "paired/$sample.after.csv"
  printf '%s exit=%s\n' "$sample" "$result"
  tail -2 "paired/$sample.log"
  [ "$result" -eq 0 ] || exit "$result"
done
