#!/usr/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
mkdir -p build/native
for object in flash_resident flash_gguf flash_holder flash_server flash_verify cuda cuda_runtime ptx sys; do
    as --64 -o "build/native/$object.o" "src/$object.s"
done
for entry in resident_main ggufdump flash_attach; do
    as --64 -o "build/native/$entry.o" "tools/$entry.s"
done
common=(build/native/flash_resident.o build/native/flash_gguf.o build/native/cuda.o build/native/cuda_runtime.o build/native/ptx.o build/native/sys.o)
link=(-dynamic-linker /lib64/ld-linux-x86-64.so.2 /usr/lib/crt1.o /usr/lib/crti.o)
ld -o build/native/resident "${link[@]}" build/native/resident_main.o \
    build/native/flash_holder.o build/native/flash_server.o build/native/flash_verify.o \
    "${common[@]}" -lc /usr/lib/crtn.o
ld -o build/native/ggufdump "${link[@]}" build/native/ggufdump.o "${common[@]}" -lc /usr/lib/crtn.o
ld -o build/native/flash-attach "${link[@]}" build/native/flash_attach.o \
    build/native/flash_verify.o "${common[@]}" -lc /usr/lib/crtn.o
