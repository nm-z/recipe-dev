#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/perf58
for case in output ffn-down; do
	fixture="$PWD/fixtures/$case"
	flock -x /home/nate/codex/asm-port/nv4.lock bash -c '
		fixture=$1; case=$2; rank=0
		for variant in scalar scalar-nc scalar-nc scalar; do
			rank=$((rank+1));root="$PWD/nc-comparison/$case/$rank-$variant";mkdir -p "$root"
			ln "$fixture/weights.bin" "$root/weights.bin"
			cp "$fixture/input.bin" "$fixture/shape.txt" "$fixture/recipe-output.bin" "$root/"
			code=0
			CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 timeout --kill-after=5s 180 "./$variant/probe_q6" q6 "$root" 1 > "$root/assembly.stdout" 2> "$root/assembly.stderr" || code=$?
			printf "%s\n" "$code" > "$root/assembly.exit"
			if test "$code" -ne 0;then cat "$root/assembly.stderr";exit 1;fi
			comparison=0
			../differential/comparator51/fixed/compare q6 "$root" > "$root/comparison.log" 2> "$root/comparison.stderr" || comparison=$?
			printf "%s\n" "$comparison" > "$root/comparison.exit"
			printf "case=%s rank=%s variant=%s " "$case" "$rank" "$variant"
			rg "measured_units=" "$root/assembly.stdout"
			tail -n 1 "$root/comparison.log"
			if test "$comparison" -ne 0;then exit 1;fi
		done
	' nc "$fixture" "$case"
done
