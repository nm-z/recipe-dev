#!/usr/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
# All GPU work runs inside the mandated locks. Run this launcher on Archy.
if test "${FLASH_LOCKED:-0}" != 1; then
    exec flock /home/nate/codex/asm-port/nv0.lock \
        flock /home/nate/codex/asm-port/nv4.lock env FLASH_LOCKED=1 "$0" "$@"
fi
./tools/check_flash_native.sh
as --64 -o build/native/flash_fixture_server.o tools/flash_fixture_server.s
as --64 -o build/native/flash_corrupt_fixture.o tools/flash_corrupt_fixture.s
ld -o build/native/flash-corrupt-fixture -dynamic-linker /lib64/ld-linux-x86-64.so.2 \
    /usr/lib/crt1.o /usr/lib/crti.o build/native/flash_corrupt_fixture.o \
    build/native/flash_resident.o build/native/flash_gguf.o build/native/cuda.o \
    build/native/cuda_runtime.o build/native/ptx.o build/native/sys.o -lc /usr/lib/crtn.o
ld -o build/native/flash-fixture-server -dynamic-linker /lib64/ld-linux-x86-64.so.2 \
    /usr/lib/crt1.o /usr/lib/crti.o build/native/flash_fixture_server.o \
    build/native/flash_holder.o build/native/flash_server.o build/native/flash_verify.o \
    build/native/flash_resident.o build/native/flash_gguf.o build/native/cuda.o \
    build/native/cuda_runtime.o build/native/ptx.o build/native/sys.o -lc /usr/lib/crtn.o
fixture_socket="$PWD/build/native/fixture-all.sock"
fixture_server_pid=''
cleanup_fixture() {
    if test -n "$fixture_server_pid"; then
        build/native/resident stop "$fixture_socket" >/dev/null 2>&1 || true
        kill "$fixture_server_pid" 2>/dev/null || true
        wait "$fixture_server_pid" 2>/dev/null || true
    fi
}
trap cleanup_fixture EXIT
start_fixture() {
    local fixture_path="$1"
    test ! -e "$fixture_socket"
    GPU_IDS=2 stdbuf -oL build/native/flash-fixture-server "$fixture_socket" "$fixture_path" >build/native/server-all.log 2>&1 &
    fixture_server_pid=$!
    for attempt in {1..100}; do
        if rg -q '^READY ' build/native/server-all.log; then
            return
        fi
        if ! kill -0 "$fixture_server_pid" 2>/dev/null; then
            cat build/native/server-all.log
            return 1
        fi
        sleep 0.1
    done
    echo 'FAIL fixture server readiness timeout'
    return 1
}
stop_fixture() {
    build/native/resident stop "$fixture_socket"
    wait "$fixture_server_pid"
    fixture_server_pid=''
    test ! -e "$fixture_socket"
}
start_fixture build/native/fixture-0.gguf
build/native/resident status "$fixture_socket"
printf ' \tSTATUS \t\r\n' | timeout 10 socat - "UNIX-CONNECT:$fixture_socket" >build/native/whitespace-status.log
rg -Fq 'ready full_model_and_mtp=0 tensors=3 host_bytes=80' build/native/whitespace-status.log
printf 'HOST per_layer_token_embd.weight -18446744073709551615\n' | timeout 10 socat - "UNIX-CONNECT:$fixture_socket" >build/native/invalid-host-row.log
rg -Fxq 'ERROR unknown command' build/native/invalid-host-row.log
printf 'HOST per_layer_token_embd.weight 5\n' | timeout 10 socat - "UNIX-CONNECT:$fixture_socket" >build/native/invalid-host-row.log
rg -Fxq 'ERROR unknown command' build/native/invalid-host-row.log
# A second holder cannot reuse the live socket; the owner must remain usable.
if GPU_IDS=2 build/native/resident serve-tensor "$fixture_socket" fixture.vector build/native/fixture-0.gguf >build/native/socket-owner.log; then
    echo 'FAIL duplicate socket owner accepted'
    exit 1
else
    test "$?" -eq 1
fi
build/native/resident status "$fixture_socket"
# The preexisting Rust binary is an independent FNRIPC01 compatibility oracle.
# It is only used when explicitly supplied; no Rust compiler is invoked.
if test "$#" -eq 1; then
    "$1" verify "$fixture_socket" all
fi
build/native/resident verify "$fixture_socket" all
stop_fixture
as --64 -o build/native/chunk-fixture.o tools/flash_chunk_fixture.s
objcopy -O binary -j .rodata.fixture build/native/chunk-fixture.o build/native/chunk-fixture.gguf
start_fixture build/native/chunk-fixture.gguf
build/native/resident verify "$fixture_socket" all | tee build/native/chunk-verification.log
rg -Fq 'VERIFIED bytes=9437184 mode=all_gpu_bytes' build/native/chunk-verification.log
build/native/flash-corrupt-fixture "$fixture_socket"
if build/native/resident verify "$fixture_socket" all >build/native/negative-byte-verification.log; then
    echo 'FAIL byte corruption accepted'
    exit 1
else
    test "$?" -eq 1
fi
rg -Fq 'verification failed tensor=fixture.chunks' build/native/negative-byte-verification.log
if test "$#" -eq 1; then
    if "$1" verify "$fixture_socket" all >build/native/negative-reference-verification.log 2>&1; then
        echo 'FAIL reference accepted byte corruption'
        exit 1
    else
        test "$?" -eq 1
    fi
    rg -Fq 'GPU data mismatch' build/native/negative-reference-verification.log
fi
stop_fixture
trap - EXIT
echo 'PASS native holder: GPU expert packing, replicated vector, host PLE, whitespace, row bounds, socket ownership, chunked full verification, byte-corruption rejection, STOP cleanup'
