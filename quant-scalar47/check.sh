#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/quant-scalar47
run() {
 local want=$1 label=$2 result
 shift 2
 if "$@" > "$label.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" > "$label.exit"
 tail -n 3 "$label.log"
 test "$result" -eq "$want"
}
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -x 9
for format in q8 q4; do
 run 0 "scalar-$format-reference" ./build/check-f32-order "$format"
 run 1 "scalar-$format-old-control" ./build/check-f32-order "$format" --old-reduction
done
run 0 scalar-q4-positive ./build/check-cuda
run 1 scalar-q4-offset ./build/check-cuda --negative
run 1 scalar-q4-nibble ./build/check-cuda --negative-nibble
run 0 scalar-legacy ./build/check-legacy-matvec
run 0 scalar-decode ./build/check-qwen-decode /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf prompt.ids qwen-expected.ids
flock -u 9
