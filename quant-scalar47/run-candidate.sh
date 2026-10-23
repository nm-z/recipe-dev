#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/quant-order
source=/home/nate/codex/asm-port/recipe-exch/differential
cp "$source/asm_matvec.rs" .
build() {
 as --64 ptx.s -o ptx.o || return
 as --64 ptx_q4.s -o ptx_q4.o || return
 for name in ptx_q6 ptx_iq1 ptx_iq2 ptx_iq4 cuda cuda_runtime; do cp "$source/$name.o" .; done
 rustc --edition 2024 -O asm_matvec.rs -C relocation-model=static -C link-arg=ptx.o -C link-arg=ptx_q4.o -C link-arg=ptx_q6.o -C link-arg=ptx_iq1.o -C link-arg=ptx_iq2.o -C link-arg=ptx_iq4.o -C link-arg=cuda.o -C link-arg=cuda_runtime.o -o asm_matvec
}
if build >build.log 2>&1; then result=0; else result=$?; fi
printf '%s\n' "$result" >build.exit
[ "$result" -eq 0 ] || exit "$result"
for format in q8 q4; do
 root=$PWD/$format-candidate
 mkdir -p "$root"
 cp "$source/suite/$format-general/"{weights.bin,input.bin,recipe-output.bin,shape.txt} "$root/"
 if CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 flock -x /home/nate/codex/asm-port/nv4.lock ./asm_matvec "$format" "$root" >"$root/assembly.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" >"$root/assembly.exit"
 [ "$result" -eq 0 ] || exit "$result"
 if "$source/compare" "$format" "$root" >"$root/comparison.log" 2>&1; then result=0; else result=$?; fi
 printf '%s\n' "$result" >"$root/comparison.exit"
 cat "$root/assembly.log" "$root/comparison.log"
done
