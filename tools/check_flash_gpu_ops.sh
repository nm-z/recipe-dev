#!/usr/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
test "$(hostname)" = archy
mkdir -p build/issue8/resume
make build/check-flash-gpu-ops
# Current bounded operator window: only the cool nv1 UUID, no model load.
lock_root=/home/nate/codex/asm-port
expected=GPU-7ed9f65b-0233-0113-dfc1-05f4039decb4
exec 8>"$lock_root/nv0.lock"
flock -n 8 || { echo 'FAIL: nv0.lock is busy' >&2; exit 1; }
exec 9>"$lock_root/nv4.lock"
flock -n 9 || { echo 'FAIL: nv4.lock is busy' >&2; exit 1; }
exec 10>"$lock_root/nv1.lock"
flock -n 10 || { echo 'FAIL: nv1.lock is busy' >&2; exit 1; }
nvidia-smi --query-compute-apps=gpu_uuid,pid,process_name --format=csv,noheader >build/issue8/resume/owners-before.log
if ! awk -F', *' -v expected="$expected" '$1 == expected { busy=1 } END { exit busy ? 1 : 0 }' build/issue8/resume/owners-before.log; then
    echo 'FAIL: nv1 has an existing compute owner' >&2
    exit 1
fi
export CUDA_DEVICE_ORDER=PCI_BUS_ID
export CUDA_VISIBLE_DEVICES="$expected"
export EXPECTED_GPU_UUID="$expected"
printf 'locks=nv0,nv4,nv1 expected_uuid=%s fixture_limit=32MiB full_model=0\n' "$expected"
timeout 30s ./build/check-flash-gpu-ops
# The locks remain held through the fixture's context/module/buffer cleanup.
