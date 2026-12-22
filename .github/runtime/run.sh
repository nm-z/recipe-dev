#!/bin/bash
# Run branch of issue #1044, never merged. It compiles the kernels that the rnj-1 chat needs on a gfx1101 card, for the
# contexts a card of 12 GB may choose, and hands them out as a cache folder. The card is a stand-in for the HSA runtime
# (made by recdev-1141 for #1141): it names the card and computes nothing, so a run ends after its kernels are compiled.
set -uo pipefail
source=$PWD
given=$source/.github/diagnose
out=$source/evidence/kernels
mkdir -p "$out" /stub /home-engi
pacman -S --noconfirm --needed zstd rocm-llvm rocm-device-libs > "$out/pacman.log" 2>&1 || { tail -5 "$out/pacman.log"; exit 1; }
pacman -Q clang rocm-llvm rocm-device-libs glibc | tee "$out/versions"
CARGO_TARGET_DIR=/tmp/kernels cargo build --release --lib --bin recipe > "$out/build.log" 2>&1 || { tail -20 "$out/build.log"; exit 1; }
rustc --edition=2024 rnj-1.rs --extern recipe=/tmp/kernels/release/librecipe.rlib -L dependency=/tmp/kernels/release/deps -o /tmp/rnj-1 || exit 1
clang -O1 -shared -fPIC -o /stub/libhsa-runtime64.so.1 "$given/hsa.c" -ldl || exit 1
curl -fsSL --retry 5 --retry-all-errors -o /tmp/rnj.gguf https://huggingface.co/lmstudio-community/rnj-1-instruct-GGUF/resolve/main/rnj-1-instruct-Q4_K_M.gguf || exit 1
echo "20db36d08f35e2fd83a8214787c22e9a7e74765c6d3fee65698a5e60d870ad26  /tmp/rnj.gguf" | sha256sum -c - || exit 1
for context in 8192 16384 32768 4096; do
	SECONDS=0
	(
		export LD_LIBRARY_PATH=/stub LD_PRELOAD=/stub/libhsa-runtime64.so.1 FAKE_WAVE=32 FAKE_CUS=54 FAKE_PROPERTIES=$given/card-64
		HOME=/home-engi RECIPE_INPUT=/tmp/rnj.gguf RECIPE_DEVICE=amd0 RECIPE_CONTEXT=$context RECIPE_MESSAGE=Hi RECIPE_TRACE=0 timeout 900 /tmp/rnj-1
	) > "$out/context-$context.log" 2>&1
	echo "context $context ended with $? after $SECONDS s, $(find /home-engi -name 'artifact.hsaco' | wc -l) kernels so far"
	tail -n 2 "$out/context-$context.log" | cut -c1-240
done
find /home-engi \( -name 'schedule-*' -o -name '.recipe-native-*' -o -name cpu-peaks -o -name failed.ll \) -delete
find /home-engi -name 'artifact.hsaco' -printf '%P %s\n'
tar -C /home-engi/.cache/recipe/native -cf - . | zstd -q -10 -o "$out/kernels-gfx1101.tar.zst"
(cd "$out" && sha256sum kernels-gfx1101.tar.zst | tee SHA256SUMS)
[ "$(find /home-engi -name 'artifact.hsaco' | wc -l)" -gt 0 ]
