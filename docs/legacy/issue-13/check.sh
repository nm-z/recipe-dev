#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../../evidence/issue-13" && pwd)
jq -e '.receipt_id == "dr-fe90121c8ab60649eb1183a577203567836a7ed21797574637a43cf97fd91147" and .session_id == "01a103df-be20-70d0-82d3-70632fb537f3" and .phase == "confirmed" and .outcome == "confirmed" and .evidence.record_kind == "user_message" and .evidence.start_offset > .starting_offset' "$root/current-abi-receipt.json" >/dev/null
jq -e '.body | contains("Timed_out_waiting_for_asmux_pane_inventory")' "$root/original-issue.json" >/dev/null
printf 'PASS confirmed current native receipt; historical failed delivery retained\n'
