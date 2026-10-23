#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/differential
for shape in 7x256 7x512 33x1536; do
	for format in q6 iq2; do
		for variant in dyadic general; do
			input="$PWD/ordered-quant/fixtures-$shape/$format-$variant"
			if test "$shape" = 7x256; then input="$PWD/canonical/$format-$variant"; fi
			root="$PWD/ordered-unroll/cases/$shape-$format-$variant"
			mkdir -p "$root"
			cp "$input/weights.bin" "$input/input.bin" "$input/shape.txt" "$input/recipe-output.bin" "$root/"
			code=0
			flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 timeout --kill-after=5s 120 ./ordered-unroll/asm_matvec "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr" || code=$?
			printf '%s\n' "$code" > "$root/assembly.exit"
			if test "$code" -ne 0; then cat "$root/assembly.stderr"; exit 1; fi
			comparison=0
			./comparator51/fixed/compare "$format" "$root" > "$root/comparison.log" 2> "$root/comparison.stderr" || comparison=$?
			printf '%s\n' "$comparison" > "$root/comparison.exit"
			printf 'case=%s-%s-%s assembly_exit=%s comparison_exit=%s\n' "$shape" "$format" "$variant" "$code" "$comparison"
			tail -n 1 "$root/comparison.log"
			if test "$comparison" -ne 0; then exit 1; fi
		done
	done
done
