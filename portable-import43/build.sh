#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
mkdir -p build receipts/bounds receipts/access
for source in ptx ptx_q6 ptx_iq2 cuda cuda_runtime; do
	as --64 "src/$source.s" -o "build/$source.o"
done
for format in q6 iq2; do
	rustc --edition 2024 -O "tests/check_$format.rs" -C link-arg="build/ptx_$format.o" -C link-arg=build/ptx.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o "build/check-$format"
done
for check in ordered_bounds unroll_access; do
	rustc --edition 2024 -O "tests/check_$check.rs" -C link-arg=build/ptx.o -C link-arg=build/ptx_q6.o -C link-arg=build/ptx_iq2.o -C relocation-model=static -o "build/check-$check"
done
(
	cd receipts/bounds
	../../build/check-ordered_bounds
) > receipts/bounds/positive.log 2> receipts/bounds/positive.stderr
printf '0\n' > receipts/bounds/positive.exit
(
	cd receipts/access
	../../build/check-unroll_access
) > receipts/access/positive.log 2> receipts/access/positive.stderr
printf '0\n' > receipts/access/positive.exit
