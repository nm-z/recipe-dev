#!/usr/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
./tools/build_flash_native.sh
for case_id in {0..16}; do
    as --64 --defsym "CASE=$case_id" -o "build/native/fixture-$case_id.o" tools/flash_fixture.s
    objcopy -O binary -j .rodata.fixture "build/native/fixture-$case_id.o" "build/native/fixture-$case_id.gguf"
    if build/native/resident plan "build/native/fixture-$case_id.gguf" >"build/native/fixture-$case_id.log"; then
        test "$case_id" -eq 0 || { echo "FAIL malformed fixture accepted: $case_id"; exit 1; }
    else
        result=$?
        test "$case_id" -ne 0 && test "$result" -eq 1 || { echo "FAIL parser status: case=$case_id status=$result"; exit 1; }
    fi
done
for gpu_ids in '' 0,0 6 1, 01 -1 0:1; do
    if GPU_IDS="$gpu_ids" build/native/resident plan build/native/fixture-0.gguf >build/native/invalid-device-list.log; then
        echo "FAIL invalid GPU_IDS accepted: $gpu_ids"
        exit 1
    else
        test "$?" -eq 1
    fi
done
build/native/ggufdump build/native/fixture-0.gguf >build/native/fixture-dump.log
rg -Fq 'T fixture.experts [4, 7, 3] type=0 off=0' build/native/fixture-dump.log
rg -Fq 'T fixture.vector [4] type=0 off=352' build/native/fixture-dump.log
rg -Fq 'T per_layer_token_embd.weight [4, 5] type=0 off=384' build/native/fixture-dump.log
# A partial model cannot use the production serve path; refusal must remove
# its temporary socket and must not initialize CUDA or allocate an arena.
if build/native/resident serve "$PWD/build/native/refused.sock" build/native/fixture-0.gguf >build/native/refused.log; then
    echo 'FAIL incomplete model accepted for full serve'
    exit 1
else
    test "$?" -eq 1
fi
test ! -e build/native/refused.sock
echo 'PASS native parser: valid fixture, 16 malformed fixtures, 7 invalid device lists, dump offsets, incomplete-model refusal'
as --64 -o build/native/dump-fixture.o tools/flash_dump_fixture.s
objcopy -O binary -j .rodata.fixture build/native/dump-fixture.o build/native/dump-fixture.gguf
build/native/ggufdump build/native/dump-fixture.gguf >build/native/dump-summary.log
build/native/ggufdump build/native/dump-fixture.gguf full >build/native/dump-full.log
for expected in 'KV a0 = 255' 'KV a1 = -3' 'KV a2 = 65534' 'KV a3 = -32768' \
    'KV a4 = 4294967295' 'KV a5 = -2147483648' 'KV a6 = 0.125' 'KV a7 = true' \
    'KV a10 = 18446744073709551615' 'KV a11 = -9223372036854775808' 'KV a12 = 0.5'; do
    rg -Fxq "$expected" build/native/dump-summary.log
    rg -Fxq "$expected" build/native/dump-full.log
done
rg -Fq '..."(233b)' build/native/dump-summary.log
rg -Fxq 'KV a9 = [0,1,2,3,4,5,6,7,8,9,10,11,...] n=17' build/native/dump-summary.log
rg -Fxq 'KV a9 = [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16] n=17' build/native/dump-full.log
if rg -Fq '..."(233b)' build/native/dump-full.log; then
    echo 'FAIL full dump truncated a string'
    exit 1
fi
echo 'PASS native dump: all 13 metadata types, scalar boundaries, UTF-8 string, summary limits, and full arrays'
