#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/perf58
for case in output ffn-down; do
	fixture="$PWD/fixtures/$case"
	flock -x /home/nate/codex/asm-port/nv4.lock bash -c '
		root=$1
		export FIXTURE_ROOT="$root" CUDA_DEVICE_ORDER=PCI_BUS_ID RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..0 RECIPE_TRACE_PATH="$root/recipe.trace"
		unset CUDA_VISIBLE_DEVICES
		printf "HOME=%s\nvisibility=unset\nreference_device=nv4\n" "$HOME" > "$root/invocation.txt"
		code=0
		timeout --kill-after=5s 240 /home/nate/codex/flashnext/fence/night-target/release/recipe run /home/nate/codex/asm-port/recipe-exch/differential/recipe_reference.rs --cfg stored --device nv4 > "$root/recipe.stdout" 2> "$root/recipe.stderr" || code=$?
		printf "%s\n" "$code" > "$root/recipe.exit"
		exit "$code"
	' reference "$fixture"
	flock -x /home/nate/codex/asm-port/nv4.lock bash -c '
		fixture=$1; case=$2; rank=0
		for variant in warp scalar scalar warp; do
			rank=$((rank+1));root="$PWD/isolation/$case/$rank-$variant";mkdir -p "$root"
			ln "$fixture/weights.bin" "$root/weights.bin"
			cp "$fixture/input.bin" "$fixture/shape.txt" "$fixture/recipe-output.bin" "$root/"
			lanes=1;if test "$variant" = warp;then lanes=32;fi
			code=0
			CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 timeout --kill-after=5s 180 "./$variant/probe_q6" q6 "$root" "$lanes" > "$root/assembly.stdout" 2> "$root/assembly.stderr" || code=$?
			printf "%s\n" "$code" > "$root/assembly.exit"
			if test "$code" -ne 0;then cat "$root/assembly.stderr";exit 1;fi
			comparison=0
			../differential/comparator51/fixed/compare q6 "$root" > "$root/comparison.log" 2> "$root/comparison.stderr" || comparison=$?
			printf "%s\n" "$comparison" > "$root/comparison.exit"
			printf "case=%s rank=%s variant=%s " "$case" "$rank" "$variant"
			rg "measured_units=" "$root/assembly.stdout"
			tail -n 1 "$root/comparison.log"
		done
	' isolation "$fixture" "$case"
done
