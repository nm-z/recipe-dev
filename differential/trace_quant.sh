#!/usr/bin/env bash
set -u
cd /home/nate/codex/asm-port/recipe-exch/differential
for format in q6 iq2; do
	root="$PWD/$format-general-trace";mkdir -p "$root/home"
	cp "$PWD/suite/$format-general/weights.gguf" "$PWD/suite/$format-general/weights.bin" "$PWD/suite/$format-general/input.bin" "$PWD/suite/$format-general/shape.txt" "$root/"
	flock -x /home/nate/codex/asm-port/nv4.lock env -u CUDA_VISIBLE_DEVICES CUDA_DEVICE_ORDER=PCI_BUS_ID HOME="$root/home" FIXTURE_ROOT="$root" RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..0 RECIPE_TRACE_PATH="$root/recipe.trace" RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out timeout --kill-after=5s 180 /home/nate/codex/flashnext/fence/night-target/release/recipe run recipe_reference.rs --cfg stored --device nv4 > "$root/recipe.stdout" 2> "$root/recipe.stderr"
	code=$?;printf "%s\n" "$code" > "$root/recipe.exit"
	printf 'trace format=%s exit=%s\n' "$format" "$code"
	if test "$code" -eq 0; then
		ir=$(awk '/native source key=/{sub(/^.*path=/,"");print;exit}' "$root/recipe.trace");cp "$ir" "$root/reference.ll"
		cubin=$(awk '/native artifact key=/{sub(/^.*path=/,"");print;exit}' "$root/recipe.trace");cp "$cubin" "$root/reference.cubin"
		cmp "$PWD/suite/$format-general/recipe-output.bin" "$root/recipe-output.bin";printf 'saved_output_cmp_exit=%s\n' "$?"
		rg 'native schedule|precision node' "$root/recipe.trace" | head -n 3
	fi
	done
