#!/usr/bin/env bash
set -euo pipefail
checker=build/check-qwen-decode-gates
root=build/qwen-decode-gates
mkdir -p "$root"
prompt=tests/fixtures/qwen-decode/prompt.ids
expected=tests/fixtures/qwen-decode/expected.ids
"$checker" valid "$prompt" "$expected" >"$root/valid.log"
for scenario in bad-ids nan-logit position-error close-error open-error; do
  result=0
  "$checker" "$scenario" "$prompt" "$expected" >"$root/$scenario.log" 2>&1 || result=$?
  [[ $result == 1 ]] || { printf 'FAIL decode gate scenario=%s exit=%s expected=1\n' "$scenario" "$result"; exit 1; }
done
rg -q 'mismatches=24' "$root/bad-ids.log"
rg -q 'finite_logits=2 vocabulary=3' "$root/nan-logit.log"
rg -q 'position=64 mismatches=0' "$root/position-error.log"
rg -q 'close=77' "$root/close-error.log"
rg -q 'FAIL model_open=2' "$root/open-error.log"
printf 'native_decode_acceptance_positive=1 controlled_failures=5 GPU_calls=0\n'
