#!/usr/bin/env bash
set -euo pipefail
checker=build/check-transformer-recipe
"$checker" --validate-inputs tests/fixtures/silu-recipe positive
"$checker" --validate-inputs tests/fixtures/transformer/fixtures positive
root=build/operator-input-negative
mkdir -p "$root"
cp -a tests/fixtures/silu-recipe/silu-direct-1 "$root/"
printf 'silu-direct-1\n' >"$root/cases.txt"
# Keep the fixture structurally valid while making the supplied up value zero.
printf '\0\0\0\0' >"$root/silu-direct-1/b.bin"
result=0
"$checker" --validate-inputs "$root" positive >"$root/result.log" 2>&1 || result=$?
cat "$root/result.log"
[[ $result == 1 ]] || { printf 'FAIL nonidentical operator input exit=%s expected=1\n' "$result"; exit 1; }
rg -q 'FAIL Recipe input projection bitwise identity' "$root/result.log"
printf 'operator_input_identity_positive_cases=12 nonidentical_up_rejected=1 GPU_calls=0\n'
