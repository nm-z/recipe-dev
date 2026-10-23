#!/bin/bash
# Flash-Next runtime attached to the permanent holder (nm-z/recipe-dev#1109).
# Restart freely: it uploads no weights. Usage: launch-runtime.sh [target dir, default target-attach]
set -euo pipefail
repo=${RECIPE_REPO:-/home/nate/work/fl-mtp-run}
cd "$repo"
target=${1:-target-attach}
run=/home/nate/codex/flash-runtime
mkdir -p "$run"
[[ -s /mnt/flash-hold/gpu/READY ]]
git rev-parse HEAD > "$run/source-head"
rm -f "$run/input.fifo"
mkfifo "$run/input.fifo"
date -Is > "$run/attach.started"
export PATH="$repo/$target/release:$PATH"
export RECIPE_CONFIG=flash RECIPE_DENSE_SPLIT=1 RECIPE_DENSE_SPLIT_MIN_BYTES=8000000 RECIPE_INFERENCE_WINDOW_POSITIONS=5 RECIPE_CONTEXT=128 RECIPE_MTP_LOOKUP=0
export RECIPE_EXPERT_PICK_COUNTS=/home/nate/codex/flash-1092-evidence/reference-router-only/spill-frequency.tsv RECIPE_EXPERT_PICK_LOG="$run/router-picks.csv"
export MTP=/mnt/sentry-nfs/flash-next-q2/mtp-Qwen3.8-Flash-Next-Q8_0.gguf
export RECIPE_ATTACH=/mnt/flash-hold/gpu RECIPE_HOST_HOLD=/mnt/flash-hold/host RECIPE_ALL_LOGITS="$run/all-logits.bin" RECIPE_GRAPH_DUMP="$run/graph"
# The writer end keeps the FIFO open, so the runtime waits for commands instead of reading EOF.
(exec 3<>"$run/input.fifo"; exec sleep infinity) < /dev/null > /dev/null 2>&1 &
echo $! > "$run/fifo-holder.pid"
setsid env -u CUDA_VISIBLE_DEVICES -u RECIPE_MESSAGE -u RECIPE_HOLD /opt/cuda/bin/cuda-gdb -batch -ex run -ex "bt 8" -ex "info cuda kernels" -ex "info cuda exceptions" -ex 'x/4i $pc' --args $repo/$target/release/recipe run /home/nate/codex/derive-probe/qwen4exp.rs --device nv4.nv0.nv1.nv3.nv5.nv6.nv7 --ctx 128 < "$run/input.fifo" > "$run/runtime.log" 2>&1 &
echo $! > "$run/cli.pid"
echo "runtime cli $(cat "$run/cli.pid")"
