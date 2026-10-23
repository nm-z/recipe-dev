#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/transformer-portable59
fixtures=/home/nate/codex/asm-port/recipe-predict/differential/frozen-7dcd7b49993a-3bc055f1bb7f/fixtures
mkdir -p empty
: > empty/cases.txt
for mode in positive negative-rmsnorm negative-rmsnorm-legacy negative-attention negative-rope negative-add; do
  if env -u EXPECTED_GPU_UUID ./check_transformer_recipe --validate-fixtures "$fixtures" "$mode" > "$mode.validate.log" 2>&1; then result=0; else result=$?; fi
  printf '%s\n' "$result" > "$mode.validate.exit"
  cat "$mode.validate.log"
  test "$result" -eq 0
done
for mode in unknown negative-silu; do
  if env -u EXPECTED_GPU_UUID ./check_transformer_recipe "$fixtures" "$mode" > "$mode.reject.log" 2>&1; then result=0; else result=$?; fi
  printf '%s\n' "$result" > "$mode.reject.exit"
  cat "$mode.reject.log"
  test "$result" -eq 2
done
if env -u EXPECTED_GPU_UUID ./check_transformer_recipe empty positive > empty.reject.log 2>&1; then result=0; else result=$?; fi
printf '%s\n' "$result" > empty.reject.exit
cat empty.reject.log
test "$result" -eq 2
