#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/f32-order39
run() {
 local want=$1 label=$2 result
 shift 2
 if "$@" > "$label.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" > "$label.exit"
 cat "$label.log"
 test "$result" -eq "$want"
}
run 0 final-build make build/check-f32-order
run 0 object-equivalence sha256sum -c ptx-object-before.sha256
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -x 9
run 0 final-positive ./build/check-f32-order
run 1 final-old-reduction ./build/check-f32-order --old-reduction
flock -u 9
for path in Makefile src/* tests/*.rs tests/*.snapshot tests/fixtures/f32-order/* build/* case/* *.rs *.log *.exit *.txt *.ids *.sh *.sha256 check-f32-order-v1; do
  [ "$path" != tested-sha256.txt ] || continue
  [ -f "$path" ] || continue
  sha256sum "$path"
done > tested-sha256.txt
sha256sum -c tested-sha256.txt >manifest-check.log
