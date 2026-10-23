#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/../../.." && pwd)
launcher=$repo/tests/run_gpu.sh
bash -n "$launcher"
awk '
  /^exec 8>/ { if (state != 0) exit 1; state=1 }
  /^flock 8$/ { if (state != 1) exit 1; state=2 }
  /^exec 9>/ { if (state != 2) exit 1; state=3 }
  /^flock 9$/ { if (state != 3) exit 1; state=4 }
  /^case \$target in$/ { if (state != 4) exit 1; checked=1 }
  END { if (!checked || state != 4) exit 1 }
' "$launcher"
rg -F 'check-iq1) modes=(negative-grid negative-index negative-delta negative-sign negative-scale negative-guard)' "$launcher" >/dev/null
rg -F 'check-iq2) modes=(negative-grid negative-sign negative-parity negative-scale negative-guard)' "$launcher" >/dev/null
rg -F 'check-iq4) modes=(negative-table negative-nibble negative-sign negative-guard)' "$launcher" >/dev/null
rg -F 'for mode in "${modes[@]}"; do negative ./build/"$target" "$mode"; done' "$launcher" >/dev/null
log=$repo/docs/evidence/issue-30/legacy-matvec.log
rg -F 'gpu_locks=nv0,nv4 visible_device=4 expected_uuid=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d target=check-legacy-matvec' "$log" >/dev/null
for operation in add matvec_f32 matvec_q8_0; do
  rg "^ptx $operation .* mismatches=0 " "$log" >/dev/null
done
rg -F 'legacy_add_mismatches=0 f32_rows=1024 q8_rows=1024 cols=4096 matvec_mismatches=0' "$log" >/dev/null
printf 'PASS launcher syntax/lock order/IQ mutation lists; saved legacy zero-mismatch output\n'
