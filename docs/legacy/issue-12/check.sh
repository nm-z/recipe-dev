#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../../evidence/issue-12" && pwd)
jq -e '.isArchived == true' "$root/upstream-state.json" >/dev/null
for n in 980 981 982 988; do
  jq -e --argjson n "$n" '.number == $n and .locked == true and .state == "open"' "$root/upstream-$n.json" >/dev/null
done
for f in recipe.rs.patch build.rs.patch old-elision-patch.json old-elision-evidence.json old-elision-calls.json base-probe-fn4.err before.json before.md before-gate.json park-gate.json; do
  test -s "$root/$f"
done
printf 'PASS saved upstream archived; four issues locked; parked patches and evidence retained\n'
