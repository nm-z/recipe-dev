#!/bin/bash
# Run branch of issue #1047, never merged: the kernels of a kv-turboquant build for every backend, and its suite check at each width.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source=$PWD
fail=0
for bits in 3.5 3 4; do
	mkdir -p "/tmp/source-$bits" "/tmp/work-$bits"
	tar -C "$source" --exclude=./target --exclude=./data --exclude=./.git -cf - . | tar -C "/tmp/source-$bits" -xf -
	sed -i "s/^kv-turboquant-bits = .*/kv-turboquant-bits = $bits/" "/tmp/source-$bits/Cargo.toml"
	(cd "/tmp/source-$bits" && cargo build --release --lib --bin recipe --features kv-turboquant 2>&1 | tail -4) || exit 1
	echo "== suite check at $bits bits"
	RECIPE_FORCE_CPU=1 RECIPE_SUITE_GROUP=kv-turboquant RECIPE_SUITE_ROOT="$here" RECIPE_SUITE_WORK="/tmp/work-$bits" RECIPE_EVIDENCE="/tmp/work-$bits/evidence.json" \
		"/tmp/source-$bits/target/release/recipe" "$here/suite.rs" 2>&1 | tail -25
	[ "${PIPESTATUS[0]}" = 0 ] || fail=1
done
echo "== kernels of every backend"
mkdir -p /opt/rocm/lib/llvm/bin /opt/cuda /tmp/kernels
pacman -S --noconfirm --needed rocm-device-libs > /tmp/pacman.log 2>&1 || { tail -5 /tmp/pacman.log; exit 1; }
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c - || exit 1
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
(cd /tmp/source-3.5 && CARGO_TARGET_DIR=/tmp/gpu cargo build --release --lib --features kv-turboquant 2>&1 | tail -2) || exit 1
out=$(dirname "$(ls -t /tmp/gpu/release/build/recipe-*/out/template-index.rs | head -1)")
ls "$out" | grep -c '\.ll$'
# One model type of each kind with an fp16 cache, and the double-state sibling of fp32.
for kind in '' -f32 -f16 -f8 -bf16 -f32-acc64; do cp "$out"/recipe-{amd,amd-gfx11,amd-gfx12,nvidia,cpu}"$kind".ll "$out"/recipe-{amd,amd-gfx11,amd-gfx12,nvidia,cpu}"$kind"-kvf16.ll /tmp/kernels/ 2>/dev/null; done
ls /tmp/kernels | tr '\n' ' '
bash "$here/kernel-check.sh" /tmp/kernels "$source/recipe.rs" "$source/Cargo.toml" || fail=1
exit $fail
