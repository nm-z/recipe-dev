#!/usr/bin/env bash
set -euo pipefail
cd /home/nate/codex/asm-port/recipe-fuse/differential
binary="$PWD/candidate52/build/check-f16"
checker="$PWD/comparator51/compare"
proof="$PWD/candidate52/proof"
mkdir -p "$proof"
for case in f16-general bf16-general f16-dyadic f16-subnormal bf16-dyadic bf16-subnormal bf16-real; do
	root="$proof/$case"
	mkdir -p "$root"
	cp "cases/$case/weights.bin" "cases/$case/input.bin" "cases/$case/shape.txt" "cases/$case/recipe-output.bin" "$root/"
	if test -e "$root/done"; then continue; fi
	format=${case%%-*}
	flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 NV4_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d bash -c 'cd "$1"; "$2" "$3" recipe "$1" > kernel.log 2>&1' candidate "$root" "$binary" "$format"
	printf '0\n' > "$root/kernel.exit"
	"$checker" "$format" "$root" > "$root/comparison.log" 2>&1
	printf '0\n' > "$root/comparison.exit"
	touch "$root/done"
	printf 'candidate52_case=%s ' "$case"
	tail -1 "$root/comparison.log"
done
for format in f16 bf16; do
	root="$proof/$format-negative-fused"
	mkdir -p "$root"
	cp "cases/$format-general/weights.bin" "cases/$format-general/input.bin" "cases/$format-general/shape.txt" "cases/$format-general/recipe-output.bin" "$root/"
	if test -e "$root/done"; then continue; fi
	set +e
	flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 NV4_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d bash -c 'cd "$1"; "$2" "$3" negative-fused "$1" > kernel.log 2>&1' candidate "$root" "$binary" "$format"
	code=$?
	set -e
	printf '%s\n' "$code" > "$root/kernel.exit"
	test "$code" -eq 1
	set +e
	"$checker" "$format" "$root" > "$root/comparison.log" 2>&1
	code=$?
	set -e
	printf '%s\n' "$code" > "$root/comparison.exit"
	test "$code" -eq 1
	touch "$root/done"
	printf 'candidate52_case=%s-negative-fused expected_exit=1 ' "$format"
	tail -1 "$root/comparison.log"
done
for format in f16 bf16; do
	root="$proof/$format-existing-positive"
	mkdir -p "$root"
	if test -e "$root/done"; then continue; fi
	set +e
	flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 NV4_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d bash -c 'cd "$1"; "$2" "$3" positive > kernel.log 2>&1' candidate "$root" "$binary" "$format"
	code=$?
	set -e
	printf '%s\n' "$code" > "$root/kernel.exit"
	printf 'candidate52_case=%s-existing-positive exit=%s ' "$format" "$code"
	tail -1 "$root/kernel.log"
	test "$code" -eq 0
	touch "$root/done"
done
