#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/differential
for format in q6 iq2; do
	input="$PWD/ordered-unroll/perf-fixtures/$format-general"
	rank=0
	for packet in ordered-quant ordered-unroll ordered-unroll ordered-quant; do
		rank=$((rank+1))
		root="$PWD/ordered-unroll/performance-clock/$format/$rank-$packet"
		mkdir -p "$root"
		cp "$input/weights.bin" "$input/input.bin" "$input/shape.txt" "$input/recipe-output.bin" "$root/"
		code=0
		flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 timeout --kill-after=5s 120 "./$packet/bench_clock" "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr" || code=$?
		printf '%s\n' "$code" > "$root/assembly.exit"
		if test "$code" -ne 0; then cat "$root/assembly.stderr"; exit 1; fi
		comparison=0
		./comparator51/fixed/compare "$format" "$root" > "$root/comparison.log" 2> "$root/comparison.stderr" || comparison=$?
		printf '%s\n' "$comparison" > "$root/comparison.exit"
		printf 'format=%s rank=%s packet=%s ' "$format" "$rank" "$packet"
		rg 'measured_units=' "$root/assembly.stdout"
		tail -n 1 "$root/comparison.log"
		if test "$comparison" -ne 0; then exit 1; fi
	done
done
