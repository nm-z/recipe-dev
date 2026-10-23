#!/bin/bash
set -u
cd /home/nate/codex/asm-port/recipe-lead/f32-order39 || exit 1
build() {
  for file in src/*.s; do as --64 -o "${file%.s}.o" "$file" || return; done
  rustc --edition 2024 -O asm_matvec.rs -C relocation-model=static -C link-arg=src/ptx.o -C link-arg=src/ptx_q4.o -C link-arg=src/ptx_q6.o -C link-arg=src/ptx_iq1.o -C link-arg=src/ptx_iq2.o -C link-arg=src/ptx_iq4.o -C link-arg=src/cuda.o -C link-arg=src/cuda_runtime.o -o asm_matvec || return
  rustc --edition 2024 -O tests/check_matvec_bounds.rs -C relocation-model=static -C link-arg=src/ptx.o -C link-arg=src/ptx_q4.o -o check_bounds
}
build >build.log 2>&1
result=$?
printf '%s\n' "$result" >build.exit
[ "$result" -eq 0 ] || exit "$result"
./check_bounds >bounds.log 2>&1
result=$?
printf '%s\n' "$result" >bounds.exit
[ "$result" -eq 0 ] || exit "$result"
CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 flock -x /home/nate/codex/asm-port/nv4.lock ./asm_matvec f32 case >positive.log 2>&1
result=$?
printf '%s\n' "$result" >positive.exit
[ "$result" -eq 0 ] || exit "$result"
/home/nate/codex/asm-port/recipe-exch/differential/compare f32 case >comparison.log 2>&1
result=$?
printf '%s\n' "$result" >comparison.exit
cat positive.log comparison.log
exit "$result"
