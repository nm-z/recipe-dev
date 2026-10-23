#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/differential
for format in q6 iq2; do
	for variant in dyadic general; do
		root="$PWD/ordered-quant/$format-$variant"
		mkdir -p "$root"
		cp "$PWD/canonical/$format-$variant/weights.bin" "$PWD/canonical/$format-$variant/input.bin" "$PWD/canonical/$format-$variant/shape.txt" "$PWD/canonical/$format-$variant/recipe-output.bin" "$root/"
		code=0
		flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 timeout --kill-after=5s 120 ./ordered-quant/asm_matvec "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr" || code=$?
		printf '%s\n' "$code" > "$root/assembly.exit"
		if test "$code" = 0; then
			comparison=0
			./comparator51/fixed/compare "$format" "$root" > "$root/comparison.log" 2> "$root/comparison.stderr" || comparison=$?
			printf '%s\n' "$comparison" > "$root/comparison.exit"
		fi
		sha256sum ordered-quant/src/*.s ordered-quant/asm_matvec.rs ordered-quant/asm_matvec ordered-quant/ptx_q6.o ordered-quant/ptx_iq2.o ptx.o ptx_q4.o ptx_iq1.o ptx_iq4.o cuda.o cuda_runtime.o comparator51/fixed/compare* "$root"/* > "$root/tested-sha256.txt"
		printf 'case=%s-%s assembly_exit=%s comparison_exit=%s\n' "$format" "$variant" "$code" "$(cat "$root/comparison.exit" 2>/dev/null || echo NA)"
		tail -n 1 "$root/comparison.log" 2>/dev/null || true
	done
done
