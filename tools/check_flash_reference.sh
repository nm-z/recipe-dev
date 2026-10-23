#!/usr/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
if test "$#" -ne 1; then
    echo 'usage: check_flash_reference.sh DECODE_LOG' >&2
    exit 2
fi
mkdir -p build/issue8
# Compare supplied native output only. This script never launches a model.
# Canonical model/head/profile/source binding and device/state gates are separate.
awk '
    /^GENERATED_IDS:/ {
        lines++
        for (i=2; i<=NF; i++) {
            if ($i !~ /^[0-9]+$/) exit 1
            print $i
            count++
        }
    }
    END { if (lines != 1 || count != 48) exit 1 }
' "$1" > build/issue8/generated.ids
if ! cmp tests/fixtures/flashnext/sep27-greedy.ids build/issue8/generated.ids; then
    echo 'FAIL Flash archived 48-ID comparison' >&2
    exit 1
fi
echo 'PASS Flash archived IDs count=48; asset/profile/state gates remain separate'
