#!/usr/bin/env bash
set -u
proof=/home/nate/codex/asm-port/recipe-lead/m05-reference-20261001T0925Z
mkdir -p "$proof"
cd /home/nate/codex/flashnext
binary=/home/nate/codex/flashnext/fence/night-target/release/recipe
model=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
prompt=/home/nate/codex/flashnext/ab/qwen2.ids
cp bench-ids.rs "$prompt" "$proof/"
sha256sum "$binary" /home/nate/codex/flashnext/fence/night-target/release/librecipe.rlib "$model" bench-ids.rs "$prompt" > "$proof/input-sha256.txt"
sha256sum /home/nate/codex/flashnext/fence/night/recipe.rs /home/nate/codex/flashnext/fence/night/cli.rs /home/nate/codex/flashnext/fence/night/build.rs /home/nate/codex/flashnext/fence/night/Cargo.toml > "$proof/source-snapshot-sha256.txt"
cp /home/nate/codex/flashnext/fence/night-build3.log "$proof/"
export CUDA_DEVICE_ORDER=PCI_BUS_ID
unset CUDA_VISIBLE_DEVICES
export MODEL="$model" BUDGET=24 VOCAB=151936
IDS=$(cat "$prompt")
export IDS
export RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out
{
  date -Is
  printf 'cwd=%s\nbinary=%s\nMODEL=%s\nIDS=%s\nBUDGET=%s\nVOCAB=%s\nCUDA_DEVICE_ORDER=%s\nCUDA_VISIBLE_DEVICES=%s\nRECIPE_TEMPLATE_ROOT=%s\n' "$PWD" "$binary" "$MODEL" "$IDS" "$BUDGET" "$VOCAB" "$CUDA_DEVICE_ORDER" "${CUDA_VISIBLE_DEVICES-unset}" "$RECIPE_TEMPLATE_ROOT"
  printf 'argv=run bench-ids.rs --cfg stored --device nv4\n'
  nvidia-smi --query-gpu=index,uuid,memory.free,utilization.gpu --format=csv,noheader -i 4
} > "$proof/invocation.txt"
timeout 120s flock -x /home/nate/codex/asm-port/nv4.lock "$binary" run bench-ids.rs --cfg stored --device nv4 > "$proof/stdout.log" 2> "$proof/stderr.log"
result=$?
printf '%s\n' "$result" > "$proof/exit.txt"
cat "$proof/stderr.log"
exit "$result"
