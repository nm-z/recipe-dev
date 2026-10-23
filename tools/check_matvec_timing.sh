#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(hostname -s) == archy ]] || { printf 'Matvec timing check requires archy\n' >&2; exit 2; }
proof=build/matvec-timing-proof
baseline=${Q6_BASELINE_SOURCE:-tests/fixtures/q6-timing-baseline.s}
[[ -f $baseline ]]
mkdir -p "$proof"
# Preserve the assembly-port lock order and hold both locks through cleanup.
exec 8>/home/nate/codex/asm-port/nv0.lock
flock -w 30 8
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -w 30 9
export CUDA_DEVICE_ORDER=PCI_BUS_ID
export CUDA_VISIBLE_DEVICES=4
printf 'gpu_locks=nv0,nv4 visible_device=4 expected_uuid=906e6ede6cded0dd5110d1bb8bf2458d\n'
sha256sum src/ptx_q6.s src/ptx.s src/cuda.s src/cuda_runtime.s \
    src/flash_cuda_api.inc tools/check_matvec_timing.s tools/check_matvec_timing.sh \
    "$baseline" > "$proof/source-before.sha256"
for source in src/ptx.s src/ptx_q6.s src/cuda.s src/cuda_runtime.s tools/check_matvec_timing.s; do
    as --64 -I . -o "$proof/$(basename "$source" .s).o" "$source"
done
as --64 -I . -o "$proof/q6-original.o" "$baseline"
objcopy --redefine-sym ptx_emit_matvec_q6_k=ptx_emit_matvec_q6_k_original "$proof/q6-original.o"
ld -o "$proof/check-matvec-timing" /usr/lib/crt1.o /usr/lib/crti.o \
    "$proof/check_matvec_timing.o" "$proof/ptx.o" "$proof/ptx_q6.o" \
    "$proof/q6-original.o" "$proof/cuda.o" "$proof/cuda_runtime.o" \
    -dynamic-linker /lib64/ld-linux-x86-64.so.2 -lc -ldl /usr/lib/crtn.o
# One focused harness invocation; no separate timing kernel or CUDA events.
set +e
timeout --signal=TERM --kill-after=2s 30s stdbuf -oL "$proof/check-matvec-timing"
result=$?
set -e
printf 'focused_check_exit=%u\n' "$result"
sha256sum -c "$proof/source-before.sha256"
sha256sum "$proof/check-matvec-timing"
for ptx in "$proof/untimed.ptx" "$proof/timed.ptx"; do
    [[ ! -f $ptx ]] || sha256sum "$ptx"
done
exit "$result"
