#!/usr/bin/env bash
set -u
cd /home/nate/codex/asm-port/recipe-exch/differential
for case in f32-general f32-7x512 f32-33x256; do
	root="$PWD/candidate39/$case";mkdir -p "$root"
	cp "$PWD/$case/weights.bin" "$PWD/$case/input.bin" "$PWD/$case/shape.txt" "$PWD/$case/recipe-output.bin" "$root/"
	flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 timeout --kill-after=5s 120 ./candidate39/asm_matvec f32 "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr"
	code=$?;printf "%s\n" "$code" > "$root/assembly.exit"
	if test "$code" -eq 0;then ./compare f32 "$root" > "$root/comparison.log" 2>&1;printf "%s\n" "$?" > "$root/comparison.exit";fi
	printf 'candidate39 case=%s assembly_exit=%s comparison_exit=%s\n' "$case" "$code" "$(cat "$root/comparison.exit" 2>/dev/null || echo NA)"
	tail -n 1 "$root/comparison.log" 2>/dev/null
	sha256sum candidate39/src/ptx.s candidate39/ptx.o candidate39/asm_matvec asm_matvec.rs compare.rs compare "$root"/*.bin "$root"/*.txt "$root"/*.stdout "$root"/*.stderr "$root"/*.log "$root"/*.exit > "$root/tested-sha256.txt"
done
