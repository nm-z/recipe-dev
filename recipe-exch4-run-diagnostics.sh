#!/usr/bin/env bash
set -euo pipefail
root=/home/nate/codex/flashnext/recipe-exch4
mkdir -p "$root"
[[ "${1:-}" == dies-free ]]
finish=$(TZ=America/Los_Angeles date -d '2026-10-01 02:34:30' +%s)
set +e
flock --close /home/nate/codex/flashnext/nv25.lock bash /home/nate/codex/flashnext/recipe-exch4-batch.sh "$finish"
result=$?
set -e
printf '%s\n' "$result" > "$root/diagnostics.exit"
/home/nate/.local/bin/dsh hook --deliver 39358c64-59c0-4765-9ea1-4a926d640378 "recipe-exch: #983 timed phase diagnostics finished exit=$result; files at archy:$root, GPU lock released; analysis and generic fix verification remain pending."
/home/nate/.local/bin/dsh hook --deliver 01a0f59c-9df6-7402-b5a7-cd09b81e7e12 "recipe-exch #983: Timed diagnostics finished exit=$result at archy:$root; resume exch4.md, read receipts and phase tables, identify largest term, implement generic fix, run paired Qwen2.5 and Flash Next verification before 02:35 PDT, leave changes uncommitted, and report to owner."
