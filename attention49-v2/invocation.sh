#!/usr/bin/env bash
set -eu
root=/home/nate/codex/asm-port/recipe-lead
packet=$root/m05-fixed-20261001T1004Z
mkdir -p "$packet/src" "$packet/tests"
cd "$root/integration"
cp Makefile "$packet/"
cp src/qwen*.s src/qwen_layout.inc src/weights.s src/gguf.s src/sys.s src/fmt.s src/heap.s src/ptx.s src/ptx_q4.s src/ptx_q6.s src/ptx_transformer.s src/ptx_attention.s src/rope.s src/cuda.s src/cuda_runtime.s "$packet/src/"
cp tests/check_qwen_config.rs tests/check_qwen_model.rs tests/check_qwen_decode.rs tests/cuda_identity.rs tests/check_cuda.rs tests/check_cuda_budget.rs tests/check_weights.rs tests/check_matvec_bounds.rs tests/check_legacy_matvec.rs "$packet/tests/"
cd "$packet"
cp "$root/run-m05-fixed-v2.sh" invocation.sh
cp "$root/m05-nv4-20261001T0915Z/proof/prompt.ids" "$root/m05-nv4-20261001T0915Z/proof/qwen-expected.ids" .
model=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
sha256sum "$model" > model-sha256.txt
run() {
 local expected=$1 label=$2 result
 shift 2
 printf '%s\t' "$label" >> commands.txt
 printf '%q ' "$@" >> commands.txt
 printf '\n' >> commands.txt
 if "$@" > "$label.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" > "$label.exit"
 test "$result" -eq "$expected"
}
run 0 build make build/check-qwen-model build/check-qwen-decode build/check-cuda build/check-cuda-budget build/check-matvec-bounds build/check-legacy-matvec
run 0 cpu-budget ./build/check-cuda-budget
run 0 cpu-bounds ./build/check-matvec-bounds
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
{
 date -Is
 printf 'cwd=%s\nCUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nEXPECTED_GPU_UUID=%s\n' "$PWD" "$CUDA_DEVICE_ORDER" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID"
 printf 'lock=%s\n' "$root/../nv4.lock"
} > environment.txt
exec 9> "$root/../nv4.lock"
flock -x 9
run 0 model ./build/check-qwen-model "$model"
run 0 decode ./build/check-qwen-decode "$model" prompt.ids qwen-expected.ids
run 0 q4-positive ./build/check-cuda
run 1 q4-offset ./build/check-cuda --negative
run 1 q4-nibble ./build/check-cuda --negative-nibble
run 0 legacy ./build/check-legacy-matvec
flock -u 9
sha256sum Makefile src/* tests/* build/* *.log *.exit *.txt *.ids *.ptx invocation.sh > tested-sha256.txt
cat cpu-budget.log cpu-bounds.log model.log decode.log legacy.log
