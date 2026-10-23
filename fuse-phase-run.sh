#!/usr/bin/env bash
set -euo pipefail
cd /home/nate/codex/flashnext
export PATH=/home/nate/codex/flashnext/fuse-phase/release:/data/toolchains/rust-arch-1.98.0:$PATH
export RECIPE_TEMPLATE_ROOT
RECIPE_TEMPLATE_ROOT=$(find /home/nate/codex/flashnext/fuse-phase/release/build -name recipe-cpu-f32.ll -printf '%h\n' | head -1)
export HOME=/home/nate/codex/flashnext/fuse-phase/run-q2
mkdir -p "$HOME"
export MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
export IDS
IDS=$(cat /home/nate/codex/flashnext/ab/qwen2.ids)
export BUDGET=24 RECIPE_TRACE=1 RECIPE_TRACE_PATH=/home/nate/codex/flashnext/fuse-phase/q2.trace
recipe run bench-ids.rs --cfg stored --device nv0 > /home/nate/codex/flashnext/fuse-phase/q2.out 2> /home/nate/codex/flashnext/fuse-phase/q2.err
