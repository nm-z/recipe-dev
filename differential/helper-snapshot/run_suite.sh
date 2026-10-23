#!/usr/bin/env bash
set -u
cd /home/nate/codex/asm-port/recipe-exch/differential
reference=/home/nate/codex/flashnext/fence/night-target/release/recipe
export RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out
export CUDA_DEVICE_ORDER=PCI_BUS_ID
unset RECIPE_TRACE RECIPE_TRACE_PATH RECIPE_TRACE_NODES
for variant in dyadic general; do
	for format in f32 q8 q4 q6 iq2 iq1 iq4; do
		root="$PWD/suite/$format-$variant"
		mkdir -p "$root/home"
		flock -x /home/nate/codex/asm-port/nv4.lock bash -c '
			root=$1; format=$2; reference=$3
			export HOME="$root/home" FIXTURE_ROOT="$root" CUDA_DEVICE_ORDER=PCI_BUS_ID
			unset CUDA_VISIBLE_DEVICES
			printf "reference_mask=unset\nreference_device=nv4\n" > "$root/invocation.txt"
			timeout --kill-after=5s 180 "$reference" run recipe_reference.rs --cfg stored --device nv4 > "$root/recipe.stdout" 2> "$root/recipe.stderr"
			rc=$?; printf "%s\n" "$rc" > "$root/recipe.exit"
			if test "$rc" -ne 0; then exit 0; fi
			export CUDA_VISIBLE_DEVICES=4
			printf "assembly_mask=4\nexpected_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d\n" >> "$root/invocation.txt"
			timeout --kill-after=5s 120 ./asm_matvec "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr"
			ac=$?; printf "%s\n" "$ac" > "$root/assembly.exit"
			if test "$ac" -eq 0; then ./compare "$format" "$root" > "$root/comparison.log" 2>&1; printf "%s\n" "$?" > "$root/comparison.exit"; fi
		' batch "$root" "$format" "$reference"
		printf 'case=%s-%s reference_exit=%s assembly_exit=%s comparison_exit=%s\n' "$format" "$variant" "$(cat "$root/recipe.exit")" "$(cat "$root/assembly.exit" 2>/dev/null || echo NA)" "$(cat "$root/comparison.exit" 2>/dev/null || echo NA)"
		if test -f "$root/comparison.log"; then tail -n 1 "$root/comparison.log"; else tail -c 600 "$root/recipe.stderr"; fi
		sha256sum "$reference" /home/nate/codex/flashnext/fence/night-target/release/librecipe.rlib recipe_reference.rs asm_matvec.rs asm_matvec compare.rs compare make_suite.rs make_suite assembly-src/src/*.s *.o "$root"/*.bin "$root"/*.gguf "$root"/*.txt "$root"/*.stdout "$root"/*.stderr "$root"/*.exit "$root"/*.log > "$root/tested-sha256.txt"
	done
done
