#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/differential
for format in q6 iq2; do
	input="$PWD/ordered-unroll/perf-fixtures/$format-general"
	flock -x /home/nate/codex/asm-port/nv4.lock bash -c '
		root=$1
		export FIXTURE_ROOT="$root" CUDA_DEVICE_ORDER=PCI_BUS_ID RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..0 RECIPE_TRACE_PATH="$root/recipe.trace"
		unset CUDA_VISIBLE_DEVICES
		printf "HOME=%s\nreference_visibility=unset\nreference_device=nv4\n" "$HOME" > "$root/invocation.txt"
		code=0
		timeout --kill-after=5s 180 /home/nate/codex/flashnext/fence/night-target/release/recipe run recipe_reference.rs --cfg stored --device nv4 > "$root/recipe.stdout" 2> "$root/recipe.stderr" || code=$?
		printf "%s\n" "$code" > "$root/recipe.exit"
		exit "$code"
	' reference "$input"
	rank=0
	for packet in ordered-quant ordered-unroll ordered-unroll ordered-quant; do
		rank=$((rank+1))
		root="$PWD/ordered-unroll/performance/$format/$rank-$packet"
		mkdir -p "$root"
		cp "$input/weights.bin" "$input/input.bin" "$input/shape.txt" "$input/recipe-output.bin" "$root/"
		code=0
		flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 timeout --kill-after=5s 120 "./$packet/bench_matvec" "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr" || code=$?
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
