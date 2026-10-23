#!/usr/bin/env bash
set -u
root=/home/nate/codex/asm-port/recipe-lead
packet=$root/budget33-20261001T0932Z
mkdir -p "$packet/src" "$packet/tests"
cd "$root/integration"
cp Makefile "$packet/"
cp src/qwen*.s src/qwen_layout.inc src/weights.s src/gguf.s src/sys.s src/fmt.s src/heap.s src/ptx.s src/ptx_q4.s src/ptx_q6.s src/ptx_transformer.s src/ptx_attention.s src/rope.s src/cuda.s src/cuda_runtime.s "$packet/src/"
cp tests/check_cuda_budget.rs tests/check_qwen_model.rs tests/cuda_identity.rs "$packet/tests/"
cd "$packet"
make build/check-cuda-budget build/check-qwen-model > build.log 2>&1
result=$?
printf '%s\n' "$result" > build.exit
if [ "$result" -ne 0 ]; then cat build.log; exit "$result"; fi
./build/check-cuda-budget > cpu.log 2>&1
result=$?
printf '%s\n' "$result" > cpu.exit
if [ "$result" -ne 0 ]; then cat cpu.log; exit "$result"; fi
objdump -dr -Mintel build/cuda.o build/cuda_runtime.o > driver-disassembly.txt
objdump -s -j .rodata build/cuda.o > driver-symbol-table.txt
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=0
export EXPECTED_GPU_UUID=GPU-c767d250-4454-d181-d648-8706b5f2fb64
model=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
{
 date -Is
 printf 'cwd=%s\nCUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nEXPECTED_GPU_UUID=%s\n' "$PWD" "$CUDA_DEVICE_ORDER" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID"
 printf 'argv=./build/check-qwen-model %s --expect-budget-rejection\n' "$model"
 nvidia-smi --query-gpu=index,uuid,memory.used,memory.free --format=csv,noheader -i 0
} > invocation.txt
flock -x "$root/../nv0.lock" ./build/check-qwen-model "$model" --expect-budget-rejection > nv0-reject.log 2>&1
result=$?
printf '%s\n' "$result" > nv0-reject.exit
sha256sum Makefile src/* tests/* build/* build.log build.exit cpu.log cpu.exit driver-*.txt invocation.txt nv0-reject.log nv0-reject.exit > tested-sha256.txt
cat cpu.log nv0-reject.log
exit "$result"
