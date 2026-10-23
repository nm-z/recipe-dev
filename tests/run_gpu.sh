#!/usr/bin/env bash
set -euo pipefail
target=${1:?GPU target required}
shift
[[ $(hostname -s) == archy ]] || { printf 'GPU checks require archy\n' >&2; exit 2; }
lock_root=/home/nate/codex/asm-port
exec 8>"$lock_root/nv0.lock"
flock 8
exec 9>"$lock_root/nv4.lock"
flock 9
export CUDA_DEVICE_ORDER=PCI_BUS_ID
export CUDA_VISIBLE_DEVICES=4
export EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
export NV4_UUID=$EXPECTED_GPU_UUID
gpu_locks=nv0,nv4
if [[ $target == check-qwen-decode || $target == check-qwen-model ]]; then
  case ${RECIPE_QWEN_GPU:-4} in
    4) ;;
    6)
      exec 7>"$lock_root/nv6.lock"
      flock -w 30 7
      export CUDA_VISIBLE_DEVICES=6
      export EXPECTED_GPU_UUID=GPU-159a0c82-e6b4-602f-cb9a-e4b76be178ba
      gpu_locks=nv0,nv4,nv6 ;;
    *) printf 'Qwen checks support coordinated nv4 or nv6 resources\n' >&2; exit 2 ;;
  esac
fi
printf 'gpu_locks=%s visible_device=%s expected_uuid=%s target=%s\n' "$gpu_locks" "$CUDA_VISIBLE_DEVICES" "$EXPECTED_GPU_UUID" "$target"
negative() {
  local result=0
  "$@" || result=$?
  [[ $result == 1 ]] || { printf 'FAIL mutation exit=%s expected=1\n' "$result" >&2; exit 1; }
}
negative_packed() {
  local result=0 log="build/packed-negative-$target.log"
  "$@" >"$log" 2>&1 || result=$?
  cat "$log"
  [[ $result == 1 ]] || { printf 'FAIL packed mutation exit=%s expected=1\n' "$result" >&2; exit 1; }
  rg -q '^rows=.* mismatches=[1-9][0-9]* bit_mismatches=' "$log" || { printf 'FAIL packed mutation produced no arithmetic mismatch receipt\n' >&2; exit 1; }
}
case $target in
  check-m04)
    make build/check-packed-recipe build/check-transformer-recipe build/check-fixture-number
    for format in f32 q8 q4 iq1 iq4; do
      for fixture in dyadic general; do
        ./build/check-packed-recipe "--$format" "tests/fixtures/m04/$format-$fixture"
      done
      negative_packed ./build/check-packed-recipe "--$format" "tests/fixtures/m04/$format-general" --negative
    done
    for format in q6 iq2; do
      ./build/check-packed-recipe "--$format" "tests/fixtures/$format-recipe/general"
      negative_packed ./build/check-packed-recipe "--$format" "tests/fixtures/$format-recipe/general" --old-reduction
    done
    root=tests/fixtures/transformer/fixtures
    ./build/check-transformer-recipe "$root" positive
    for op in rmsnorm rope attention add; do negative ./build/check-transformer-recipe "$root" "negative-$op"; done
    ./build/check-transformer-recipe tests/fixtures/silu-recipe positive
    negative ./build/check-transformer-recipe tests/fixtures/silu-recipe negative-silu
    printf 'M04_PASS matvec_formats=7 transformer_operations=5 criteria=actual_Recipe unchanged_gates=true\n' ;;
  check-cuda)
    make build/check-cuda
    ./build/check-cuda
    negative ./build/check-cuda --negative
    negative ./build/check-cuda --negative-nibble ;;
  check-transformer)
    make build/check-transformer
    ./build/check-transformer
    for op in rmsnorm silu rope; do negative ./build/check-transformer --negative-"$op"; done ;;
  check-attention)
    make build/check-attention
    ./build/check-attention
    negative ./build/check-attention --negative-gqa ;;
  check-q6-recipe)
    make build/check-packed-recipe
    for fixture in general 7x256-q6-dyadic 7x512-q6-general 7x512-q6-dyadic 33x1536-q6-general 33x1536-q6-dyadic; do
      ./build/check-packed-recipe "tests/fixtures/q6-recipe/$fixture"
    done
    negative ./build/check-packed-recipe tests/fixtures/q6-recipe/general --old-reduction ;;
  check-q6)
    make build/check-q6
    ./build/check-q6 positive
    for mode in negative-high negative-low negative-scale negative-guard; do negative ./build/check-q6 "$mode"; done ;;
  check-legacy-matvec)
    make build/"$target"
    ./build/"$target" ;;
  check-iq2-recipe)
    make build/check-packed-recipe
    for fixture in general 7x256-iq2-dyadic 7x512-iq2-general 7x512-iq2-dyadic 33x1536-iq2-general 33x1536-iq2-dyadic; do
      ./build/check-packed-recipe --iq2 "tests/fixtures/iq2-recipe/$fixture"
    done
    negative ./build/check-packed-recipe --iq2 tests/fixtures/iq2-recipe/general --old-reduction ;;
  check-iq1|check-iq2|check-iq4)
    make build/"$target"
    ./build/"$target" positive
    case $target in
      check-iq1) modes=(negative-grid negative-index negative-delta negative-sign negative-scale negative-guard) ;;
      check-iq2) modes=(negative-grid negative-sign negative-parity negative-scale negative-guard) ;;
      check-iq4) modes=(negative-table negative-nibble negative-sign negative-guard) ;;
    esac
    for mode in "${modes[@]}"; do negative ./build/"$target" "$mode"; done ;;
  check-extra-formats)
    make build/check-packed-recipe
    for format in q3 q5; do
      for fixture in dyadic general real; do
        ./build/check-packed-recipe "--$format" "tests/fixtures/extra-formats/$format-$fixture"
      done
      negative ./build/check-packed-recipe "--$format" "tests/fixtures/extra-formats/$format-general" --negative
    done
    for fixture in dyadic general subnormal real; do
      ./build/check-packed-recipe --bf16 "tests/fixtures/extra-formats/bf16-$fixture"
    done
    negative ./build/check-packed-recipe --bf16 tests/fixtures/extra-formats/bf16-general --negative ;;
  check-q5-q3)
    make build/check-q5-q3
    for format in q5 q3; do
      ./build/check-q5-q3 "$format" positive
      for mode in negative-high negative-low negative-scale; do negative ./build/check-q5-q3 "$format" "$mode"; done
    done ;;
  check-f16)
    make build/check-f16
    for format in f16 bf16; do
      ./build/check-f16 "$format" positive
      for mode in negative-sign negative-convert negative-stride negative-column-guard negative-row-guard negative-subnormal; do
        negative ./build/check-f16 "$format" "$mode"
      done
    done ;;
  check-f16-order)
    make build/check-f16
    for format in f16 bf16; do
      ./build/check-f16 "$format" recipe "tests/fixtures/$format-order"
      negative ./build/check-f16 "$format" negative-fused "tests/fixtures/$format-order"
    done ;;
  check-f32-order|check-quant-order)
    make build/check-f32-order
    formats=(f32)
    [[ $target != check-quant-order ]] || formats=(q8 q4)
    for format in "${formats[@]}"; do
      ./build/check-f32-order "$format"
      negative ./build/check-f32-order "$format" --old-reduction
    done ;;
  check-silu-recipe)
    make build/check-transformer-recipe build/check-fixture-number
    root=tests/fixtures/silu-recipe
    bash tests/transformer_fixture.sh "$root" positive
    ./build/check-transformer-recipe "$root" positive
    negative ./build/check-transformer-recipe "$root" negative-silu ;;
  check-transformer-recipe)
    make build/check-transformer-recipe build/check-fixture-number
    root=tests/fixtures/transformer/fixtures
    for mode in positive negative-rmsnorm negative-rmsnorm-legacy negative-rope negative-attention negative-add; do
      bash tests/transformer_fixture.sh "$root" "$mode"
      if [[ $mode == positive ]]; then ./build/check-transformer-recipe "$root" "$mode"
      else negative ./build/check-transformer-recipe "$root" "$mode"; fi
    done ;;
  check-resident-matvec)
    make build/check-resident-matvec
    ./build/check-resident-matvec /home/nate/work/recipe-asm/build/flashnext.sock ;;
  check-qwen-model|check-qwen-decode)
    [[ ${RECIPE_LARGE_ALLOC_OK:-0} == 1 ]] || { printf 'Full-model checks require lead-coordinated resources and RECIPE_LARGE_ALLOC_OK=1\n' >&2; exit 2; }
    make build/"$target"
    if [[ $target == check-qwen-model ]]; then ./build/"$target" "${1:?MODEL required}"
    else ./build/"$target" "${1:?MODEL required}" "${2:?PROMPT_IDS required}" "${3:?EXPECTED_IDS required}"; fi ;;
  *) printf 'Unknown GPU target: %s\n' "$target" >&2; exit 2 ;;
esac
