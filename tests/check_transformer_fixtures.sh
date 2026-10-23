#!/usr/bin/env bash
set -euo pipefail
root=build/preflight-fixtures
mkdir -p "$root/case"
fixture() {
  printf 'case\n' > "$root/cases.txt"
  printf 'rmsnorm 8 0 0 0 1 8 0 10000 0.125\n' > "$root/case/shape.txt"
  for name in a.bin b.bin input.bin recipe-output.bin; do
    head -c 32 /dev/zero > "$root/case/$name"
  done
  : > "$root/case/recipe-trace.log"
}
accepted=0
rejected=0
accept() { bash tests/transformer_fixture.sh "$root" "$1" >/dev/null; accepted=$((accepted + 1)); }
reject() {
  if bash tests/transformer_fixture.sh "$root" "$1" > "$root/last.log" 2>&1; then
    printf 'FAIL fixture rejection mode=%s\n' "$1" >&2
    exit 1
  fi
  rejected=$((rejected + 1))
}
fixture
for mode in positive negative-rmsnorm negative-rmsnorm-legacy; do accept "$mode"; done
for mode in positve negative-add ''; do reject "$mode"; done
for text in '' $'\n' $'case\ncase\n' $'../case\n'; do
  printf '%s' "$text" > "$root/cases.txt"
  reject positive
done
fixture
for shape in \
  'unknown 8 0 0 0 1 8 0 10000' \
  'rmsnorm 0 0 0 0 1 8 0 10000' \
  'rmsnorm 4294967296 0 0 0 1 8 0 10000' \
  'rmsnorm 8 0 0 0 1 8 0 NaN' \
  'rmsnorm 8 0 0 0 1 8 0 10000 inf' \
  'rmsnorm 8 0 0' \
  'attention 8 3 2 4 1 28 0 10000' \
  'rope 8 2 1 4 1 16 3 10000'; do
  printf '%s\n' "$shape" > "$root/case/shape.txt"
  reject positive
done
fixture
for length in 0 4 36; do
  head -c "$length" /dev/zero > "$root/case/input.bin"
  reject positive
done
rm "$root/case/input.bin"
reject positive
printf 'fixture_positive_cases=%s fixture_negative_cases=%s GPU_calls=0\n' "$accepted" "$rejected"
