#!/usr/bin/env bash
set -u
cd /home/nate/codex/asm-port/recipe-exch/differential
for variant in dyadic general; do
	for format in f32 q8 q4 q6 iq2 iq1 iq4; do
		root="$PWD/canonical/$format-$variant";mkdir -p "$root"
		cp "$PWD/suite/$format-$variant/weights.gguf" "$PWD/suite/$format-$variant/weights.bin" "$PWD/suite/$format-$variant/input.bin" "$PWD/suite/$format-$variant/shape.txt" "$root/"
		flock -x /home/nate/codex/asm-port/nv4.lock bash -c '
			root=$1;format=$2
			export FIXTURE_ROOT="$root" CUDA_DEVICE_ORDER=PCI_BUS_ID RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..0 RECIPE_TRACE_PATH="$root/recipe.trace"
			unset CUDA_VISIBLE_DEVICES
			printf "HOME=%s\nCUDA_VISIBLE_DEVICES=unset\nRECIPE_DEVICE=nv4\n" "$HOME" > "$root/invocation.txt"
			timeout --kill-after=5s 180 /home/nate/codex/flashnext/fence/night-target/release/recipe run recipe_reference.rs --cfg stored --device nv4 > "$root/recipe.stdout" 2> "$root/recipe.stderr";rc=$?;printf "%s\n" "$rc" > "$root/recipe.exit"
			if test "$rc" -ne 0;then exit 0;fi
			export CUDA_VISIBLE_DEVICES=4
			printf "assembly_visibility=4\n" >> "$root/invocation.txt"
			timeout --kill-after=5s 120 ./asm_matvec "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr";ac=$?;printf "%s\n" "$ac" > "$root/assembly.exit"
			if test "$ac" -eq 0;then ./compare "$format" "$root" > "$root/comparison.log" 2>&1;printf "%s\n" "$?" > "$root/comparison.exit";fi
		' batch "$root" "$format"
		printf 'canonical=%s-%s reference_exit=%s comparison_exit=%s\n' "$format" "$variant" "$(cat "$root/recipe.exit")" "$(cat "$root/comparison.exit" 2>/dev/null || echo NA)"
		tail -n 1 "$root/comparison.log" 2>/dev/null
		sha256sum archived-sha256.txt recipe_reference.rs asm_matvec.rs asm_matvec compare.rs compare assembly-src/src/*.s ptx.o ptx_q4.o ptx_q6.o ptx_iq1.o ptx_iq2.o ptx_iq4.o cuda.o cuda_runtime.o "$root"/*.bin "$root"/*.gguf "$root"/*.txt "$root"/*.stdout "$root"/*.stderr "$root"/*.exit "$root"/*.log "$root"/*.trace > "$root/tested-sha256.txt"
	done
done
