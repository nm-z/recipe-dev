#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
for format in q6 iq2; do
	mkdir -p "receipts/$format-positive"
	code=0
	flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d timeout --kill-after=5s 120 bash -c 'cd "$1"; "$2" positive' positive "$PWD/receipts/$format-positive" "$PWD/build/check-$format" > "receipts/$format-positive/positive.log" 2> "receipts/$format-positive/positive.stderr" || code=$?
	printf '%s\n' "$code" > "receipts/$format-positive/positive.exit"
	if test "$code" -ne 0; then cat "receipts/$format-positive/positive.stderr"; exit 1; fi
	tail -n 1 "receipts/$format-positive/positive.log"
done
