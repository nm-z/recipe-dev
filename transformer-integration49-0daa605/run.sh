#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/transformer-integration49-0daa605
export CUDA_DEVICE_ORDER=PCI_BUS_ID
export CUDA_VISIBLE_DEVICES=4
export EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -x 9
printf 'CUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nEXPECTED_GPU_UUID=%s\n' "$CUDA_DEVICE_ORDER" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID" > environment.txt
printf '%s\n' './build/check-qwen-decode /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf prompt.ids qwen-expected.ids' > decode.invocation
nvidia-smi --query-gpu=uuid,memory.used,memory.free,temperature.gpu --format=csv > before.csv
sha256sum /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf > model-sha256.txt
if ./build/check-qwen-decode /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf prompt.ids qwen-expected.ids > decode.log 2>&1; then result=0; else result=$?; fi
printf '%s\n' "$result" > decode.exit
nvidia-smi --query-gpu=uuid,memory.used,memory.free,temperature.gpu --format=csv > after.csv
cat decode.log
exit "$result"
