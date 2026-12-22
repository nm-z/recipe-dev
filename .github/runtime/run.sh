#!/bin/bash
# Run branch of issue #679, never merged: the programs and the finished kernels with which a GeForce RTX 2050 checks the
# sparse attention against its definition and measures its step rates. The stand-in driver names that card and runs nothing.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)/run679
out=$PWD/evidence/card
mkdir -p "$out/cache" /opt/rocm/lib/llvm/bin /opt/cuda /stub
note() { echo "$*" | tee -a "$out/result"; }
pacman -S --noconfirm --needed rocm-device-libs > "$out/pacman.log" 2>&1
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
curl -fsSL --retry 5 --retry-all-errors https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz -o /nvcc.tar.xz \
	&& echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /nvcc.tar.xz" | sha256sum -c - && tar -xJf /nvcc.tar.xz -C /opt/cuda --strip-components=1 || { note "no NVIDIA tools"; exit 1; }
clang -O1 -shared -fPIC -DMAJOR=8 -DMINOR=6 -DTHREADS=1536 -DSHARED=102400 -DOPTIN=101376 -DDRIVER=13050 -DMEMORY=3974430720ull -o /stub/libcuda.so.1 "$here/cuda.c" || exit 1
CARGO_TARGET_DIR=/gpu cargo build --release --lib > "$out/build.log" 2>&1 || { note "build failed"; tail -40 "$out/build.log"; exit 1; }
for program in "$here/../suite.rs" "$here/rate.rs" "$here/issue.rs"; do
	rustc --edition=2024 -O "$program" --extern recipe=/gpu/release/librecipe.rlib -L dependency=/gpu/release/deps -o "$out/$(basename "$program" .rs)" || { note "$program failed"; exit 1; }
done
one() { # run program [NAME=VALUE...] -- [argument...]
	local run=$1 program=$2 values=(); shift 2
	while [ "$1" != -- ]; do values+=("$1"); shift; done; shift
	mkdir -p "/run679/$run/work" "$out/cache/$run"
	env HOME="/run679/$run" RECIPE_DEVICE=nv0 LD_LIBRARY_PATH=/stub RECIPE_SUITE_ROOT="$here/.." RECIPE_SUITE_WORK="/run679/$run/work" RECIPE_EVIDENCE="/run679/$run/suite.json" "${values[@]}" timeout 1200 "$out/$program" "$@" > "$out/$run.log" 2>&1
	note "$run ended with $? on the stand-in"
	find "/run679/$run/.cache/recipe/native" -name 'artifact.*' | while read -r file; do
		mkdir -p "$out/cache/$run/$(basename "$(dirname "$file")")" && cp "$file" "$out/cache/$run/$(basename "$(dirname "$file")")/"
	done
	note "$run $(find "$out/cache/$run" -name 'artifact.cubin' | wc -l) kernels for the card"
}
# The case of the issue with the program itself on the processor; its logits go along for the comparison with the card.
mkdir -p "$out/issue"
RECIPE_FORCE_CPU=1 ISSUE_OUT="$out/issue" timeout 600 "$here/../../../target/release/recipe" run "$here/issue.rs" --device cpu > "$out/issue-cpu.log" 2>&1
note "case of the issue on the processor ended with $?"
grep -E '^index|PASS|panicked' "$out/issue-cpu.log"
one indexer suite -- --indexer &
one issue-indexed rate RATE_CASE=issue -- &
one issue-dense rate RATE_CASE=issue RATE_KEEP=0 -- &
one long-indexed rate RATE_CASE=long -- &
one long-dense rate RATE_CASE=long RATE_KEEP=0 -- &
one case issue -- &
wait
cp "$here/card.sh" "$here/ask-only.sh" "$out/"
du -sh "$out"; cat "$out/result"
exit 0
