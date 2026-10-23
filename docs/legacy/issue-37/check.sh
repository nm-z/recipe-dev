#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../../evidence/issue-37" && pwd)
rg -F 'Anti-slop was deleted by Nate, never run it.' "$root/assembly-member-order.md" >/dev/null
jq -e '.number == 37 and (.body | contains("c7bb7a1ce47e3c016cf3f40b3c091894402058d8552784c2751f905725208973") and contains("`gate_status` | `FAIL`") and contains("`gate_rule` | `CORE`") and contains("`deliveries_after_gate_failure` | `1`"))' "$root/original-issue.json" >/dev/null
jq -e 'length > 0' "$root/issue-37-comments.json" >/dev/null
printf 'PASS explicit deletion instruction and historical FAIL/post-failure delivery retained\n'
