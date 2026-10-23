#!/usr/bin/env bash
set -euo pipefail
root=${1:?Fixture root required}
mode=${2:?Fixture mode required}
case $mode in
  positive|negative-rmsnorm|negative-rmsnorm-legacy|negative-rope|negative-attention|negative-add|negative-silu) ;;
  *) printf 'Unknown mode: %s\n' "$mode" >&2; exit 1 ;;
esac
fail() { printf 'Fixture validation: %s\n' "$*" >&2; exit 1; }
u32() {
  [[ $1 =~ ^[0-9]+$ ]] || return 1
  local normalized
  # The value, rather than its original width, determines the u32 boundary.
  normalized=$(sed 's/^0*//' <<< "$1")
  normalized=${normalized:-0}
  (( ${#normalized} <= 10 )) || return 1
  (( 10#$normalized <= 4294967295 ))
}
extent() {
  local file=$1 a=$2 b=${3:-1}
  (( a <= 9223372036854775807 / 4 / b )) || fail "$file: byte extent overflow"
  local bytes=$((a * b * 4)) actual
  actual=$(stat -c %s -- "$file") || fail "$file: missing file"
  [[ $actual == "$bytes" ]] || fail "$file: expected $bytes bytes, found $actual"
}
declare -A seen=()
count=0
applicable=0
[[ -f $root/cases.txt ]] || fail 'Read cases.txt'
while IFS= read -r id || [[ -n $id ]]; do
  [[ $id =~ ^[a-zA-Z0-9_-]+$ ]] || fail "Invalid case ID: $id"
  [[ ! -v seen[$id] ]] || fail "Duplicate case ID: $id"
  seen[$id]=1
  directory=$root/$id
  [[ -f $directory/shape.txt ]] || fail "$id: missing shape.txt"
  shape=$(cat -- "$directory/shape.txt")
  read -ra fields <<< "${shape//$'\n'/ }"
  (( ${#fields[@]} == 9 || ${#fields[@]} == 10 )) || fail "$id: expected 9 or 10 shape fields"
  op=${fields[0]}
  case $op in rmsnorm|silu|add|attention|rope) ;; *) fail "$id: unknown operation $op" ;; esac
  for i in {1..7}; do
    u32 "${fields[i]}" || fail "$id: dimensions must fit u32"
    fields[i]=$(sed 's/^0*//' <<< "${fields[i]}")
    fields[i]=${fields[i]:-0}
  done
  n=$((10#${fields[1]})); h=$((10#${fields[2]})); kv=$((10#${fields[3]}))
  d=$((10#${fields[4]})); tokens=$((10#${fields[5]})); channels=$((10#${fields[6]})); rd=$((10#${fields[7]}))
  (( n > 0 && tokens > 0 && channels > 0 )) || fail "$id: required dimensions must be positive"
  ./build/check-fixture-number "${fields[8]}" positive || fail "$id: invalid base"
  if (( ${#fields[@]} == 10 )); then
    ./build/check-fixture-number "${fields[9]}" finite || fail "$id: invalid scalar"
  fi
  if [[ $op == attention || $op == rope ]]; then
    (( h > 0 && kv > 0 && d > 0 && h % kv == 0 && n % d == 0 && n / d == h && channels % d == 0 && channels / d == h + 2 * kv )) || fail "$id: inconsistent attention dimensions"
    if [[ $op == rope ]]; then
      (( rd > 0 && rd <= d && rd % 2 == 0 )) || fail "$id: invalid rotary dimension"
    fi
  else
    (( tokens == 1 && channels == n )) || fail "$id: inconsistent vector dimensions"
    [[ $op != silu || ${#fields[@]} == 10 ]] || fail "$id: SiLU requires its reference scalar"
    extent "$directory/a.bin" "$n"
    extent "$directory/b.bin" "$n"
  fi
  extent "$directory/input.bin" "$channels" "$tokens"
  extent "$directory/recipe-output.bin" "$n" "$tokens"
  [[ -f $directory/recipe-trace.log ]] || fail "$id: missing reference trace"
  if [[ $mode == positive || $mode == negative-$op || $mode == negative-rmsnorm-legacy && $op == rmsnorm ]]; then
    applicable=$((applicable + 1))
  fi
  count=$((count + 1))
done < "$root/cases.txt"
(( count > 0 && applicable > 0 )) || fail 'The selected suite contains no applicable cases'
printf 'fixture_cases=%s applicable_cases=%s mode=%s validation=PASS GPU_calls=0\n' "$count" "$applicable" "$mode"
