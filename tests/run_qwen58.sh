#!/usr/bin/env bash
set -euo pipefail

# Run on the cool nv1 device. The historical nv4 UUID is currently on nv2.
[[ $(hostname -s) == archy ]] || { printf 'Qwen58 requires archy\n' >&2; exit 2; }
root=$(cd "$(dirname "$0")/.." && pwd)
model=${1:?MODEL required}
baseline_source=${2:-}
baseline_sha=5428d34ed02cc31e27093cc690528850ede0b62e
output=${RECIPE_QWEN58_OUTPUT:-"$root/build/qwen58"}
mkdir -p "$output"
output=$(cd "$output" && pwd)

if [[ -z $baseline_source ]]; then
  baseline_source=$(mktemp -d "$output/baseline-source.XXXXXXXX")
  git -C "$root" archive "$baseline_sha" | tar -xf - -C "$baseline_source"
fi
baseline_source=$(cd "$baseline_source" && pwd)
[[ $baseline_source != "$root" ]] || { printf 'Baseline must be separate from candidate\n' >&2; exit 2; }
# The identical test-only export runs after timing in both variants.
cp "$root/tests/check_qwen_decode.s" "$baseline_source/tests/check_qwen_decode.s"
make -C "$baseline_source" -j2 build/check-qwen-decode >"$output/baseline-build.log" 2>&1
make -C "$root" -j2 build/check-qwen-decode build/check-packed-recipe >"$output/candidate-build.log" 2>&1

exec 8>/home/nate/codex/asm-port/nv0.lock
flock -w 30 8
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -w 30 9
exec 7>/home/nate/codex/asm-port/nv1.lock
flock -w 30 7
export CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=1
export EXPECTED_GPU_UUID=GPU-7ed9f65b-0233-0113-dfc1-05f4039decb4
printf 'baseline_source_sha=%s visible_device=1 expected_uuid=%s locks=nv0,nv4,nv1\n' "$baseline_sha" "$EXPECTED_GPU_UUID"
nvidia-smi --query-gpu=index,uuid,pci.bus_id,temperature.gpu,memory.used --format=csv,noheader -i 1 >"$output/gpu-before.csv"

cd "$root"
for fixture in general 7x256-q6-dyadic 7x512-q6-general 7x512-q6-dyadic 33x1536-q6-general 33x1536-q6-dyadic; do
  timeout 30s ./build/check-packed-recipe --q6-parallel "tests/fixtures/q6-recipe/$fixture" >"$output/$fixture.log" 2>&1
  rg -q 'mismatches=0 bit_mismatches=0 guard_mismatches=0 upload_mismatches=0' "$output/$fixture.log"
done
negative_exit=0
timeout 30s ./build/check-packed-recipe --q6-parallel tests/fixtures/q6-recipe/general --old-reduction >"$output/old-reduction.log" 2>&1 || negative_exit=$?
[[ $negative_exit == 1 ]] || { cat "$output/old-reduction.log"; exit 1; }
rg -q 'mismatches=[1-9][0-9]*' "$output/old-reduction.log"

run_model() {
  local label=$1 binary=$2
  RECIPE_QWEN_LOGITS_PATH="$output/$label.logits" timeout 120s "$binary" "$model" \
    tests/fixtures/qwen-decode/prompt.ids tests/fixtures/qwen-decode/expected.ids >"$output/$label.log" 2>&1
  rg -q 'prompt_tokens=40 generated_ids=24 decode_steps=23 position=63 mismatches=0 finite_logits=151936 vocabulary=151936 close=0' "$output/$label.log"
  [[ $(stat -c %s "$output/$label.logits") == 607744 ]]
  cat "$output/$label.log"
}
run_model A1 "$baseline_source/build/check-qwen-decode"
run_model B1 "$root/build/check-qwen-decode"
run_model B2 "$root/build/check-qwen-decode"
run_model A2 "$baseline_source/build/check-qwen-decode"
for label in B1 B2 A2; do cmp "$output/A1.logits" "$output/$label.logits"; done
nvidia-smi --query-gpu=index,uuid,pci.bus_id,temperature.gpu,memory.used --format=csv,noheader -i 1 >"$output/gpu-after.csv"

awk '
  /^prefill_seconds=/ {
    split($2, timing, "=")
    if (FILENAME ~ /A[12][.]log$/) { a += timing[2]; an++ }
    else { b += timing[2]; bn++ }
  }
  END {
    if (an != 2 || bn != 2 || a <= 0 || b <= 0) exit 1
    printf "baseline_steps_s=%.9f candidate_steps_s=%.9f candidate_ratio=%.9f final_logits_bytes=607744 identical=true samples_per_variant=2\n", 46/a, 46/b, a/b
    if (b >= a) exit 1
  }
' "$output/A1.log" "$output/B1.log" "$output/B2.log" "$output/A2.log" | tee "$output/summary.log"
