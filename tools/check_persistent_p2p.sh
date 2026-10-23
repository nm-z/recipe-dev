#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(hostname -s) == archy ]] || { printf 'Persistent P2P check requires archy\n' >&2; exit 2; }
exec 8>/home/nate/codex/asm-port/nv0.lock
flock -w 30 8
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -w 30 9
export CUDA_DEVICE_ORDER=PCI_BUS_ID
unset CUDA_VISIBLE_DEVICES
timeout --signal=TERM --kill-after=2s 35s stdbuf -oL ./build/flash-micro persistent 0,1,2,3,4,5 10240 100
