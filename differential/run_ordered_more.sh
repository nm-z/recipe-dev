#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/differential
for shape in 7x512 33x1536; do
	for format in q6 iq2; do
		for variant in dyadic general; do
			root="$PWD/ordered-quant/fixtures-$shape/$format-$variant"
			flock -x /home/nate/codex/asm-port/nv4.lock bash -c '
				root=$1; format=$2
				export FIXTURE_ROOT="$root" CUDA_DEVICE_ORDER=PCI_BUS_ID RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..0 RECIPE_TRACE_PATH="$root/recipe.trace"
				unset CUDA_VISIBLE_DEVICES
				printf "HOME=%s\nreference_visibility=unset\nreference_device=nv4\n" "$HOME" > "$root/invocation.txt"
				reference=0
				timeout --kill-after=5s 180 /home/nate/codex/flashnext/fence/night-target/release/recipe run recipe_reference.rs --cfg stored --device nv4 > "$root/recipe.stdout" 2> "$root/recipe.stderr" || reference=$?
				printf "%s\n" "$reference" > "$root/recipe.exit"
				if test "$reference" -ne 0; then exit 0; fi
				export CUDA_VISIBLE_DEVICES=4
				printf "assembly_visibility=4\n" >> "$root/invocation.txt"
				assembly=0
				timeout --kill-after=5s 120 ./ordered-quant/asm_matvec "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr" || assembly=$?
				printf "%s\n" "$assembly" > "$root/assembly.exit"
				if test "$assembly" -ne 0; then exit 0; fi
				comparison=0
				./comparator51/fixed/compare "$format" "$root" > "$root/comparison.log" 2> "$root/comparison.stderr" || comparison=$?
				printf "%s\n" "$comparison" > "$root/comparison.exit"
			' ordered "$root" "$format"
			printf 'case=%s-%s-%s reference_exit=%s assembly_exit=%s comparison_exit=%s\n' "$shape" "$format" "$variant" "$(cat "$root/recipe.exit")" "$(cat "$root/assembly.exit" 2>/dev/null || echo NA)" "$(cat "$root/comparison.exit" 2>/dev/null || echo NA)"
			tail -n 1 "$root/comparison.log" 2>/dev/null || true
			sha256sum archived-sha256.txt recipe_reference.rs ordered-quant/src/*.s ordered-quant/asm_matvec.rs ordered-quant/asm_matvec ordered-quant/ptx_q6.o ordered-quant/ptx_iq2.o ptx.o ptx_q4.o ptx_iq1.o ptx_iq4.o cuda.o cuda_runtime.o comparator51/fixed/compare* "$root"/*.bin "$root"/*.gguf "$root"/*.txt "$root"/*.stdout "$root"/*.stderr "$root"/*.trace "$root"/*.log "$root"/*.exit > "$root/tested-sha256.txt"
		done
	done
done
