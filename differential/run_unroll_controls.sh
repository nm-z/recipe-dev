#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/differential/ordered-unroll
for format in q6 iq2; do
	modes=(positive negative-guard)
	if test "$format" = q6; then modes+=(negative-high negative-low negative-scale negative-fast-high negative-fast-low negative-fast-input); else modes+=(negative-grid negative-sign negative-parity negative-scale negative-fast-input); fi
	for mode in "${modes[@]}"; do
		root="$PWD/checks/$format/$mode"
		mkdir -p "$root"
		code=0
		flock -x /home/nate/codex/asm-port/nv4.lock env CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=4 EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d timeout --kill-after=5s 120 bash -c 'cd "$1"; "$2" "$3"' check "$root" "$PWD/check_$format" "$mode" > "$root/result.log" 2> "$root/stderr.log" || code=$?
		printf '%s\n' "$code" > "$root/exit.txt"
		expected=1
		if test "$mode" = positive; then expected=0; fi
		if test "$code" != "$expected"; then printf 'unexpected_exit format=%s mode=%s expected=%s actual=%s\n' "$format" "$mode" "$expected" "$code"; exit 1; fi
		tail -n 1 "$root/result.log"
		sha256sum "src/ptx_$format.s" "ptx_$format.o" "check_$format.rs" "check_$format" "$root"/*.log "$root"/*.ptx "$root"/exit.txt > "$root/tested-sha256.txt"
	done
done
