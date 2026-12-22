#!/bin/bash
# Run branch of issue #1047, never merged: the finished kv-turboquant cache at every width, its kernels for every backend, and Qwen3 against llama.cpp.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); source=$PWD; work=$(mktemp -d); fail=0
. "$here/variants.sh"
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1), $(date)"
variants "3 3.5 4"
echo "== kernel templates of every backend"
pacman -S --noconfirm --needed rocm-device-libs > "$work/pacman.log" 2>&1 || tail -5 "$work/pacman.log"
mkdir -p /opt/rocm/lib/llvm/bin /opt/cuda; ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
curl -fsSL --retry 5 --retry-all-errors -o "$work/nvcc.tar.xz" https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  $work/nvcc.tar.xz" | sha256sum -c - && tar -xJf "$work/nvcc.tar.xz" -C /opt/cuda --strip-components=1
(cd "$source" && cargo check --lib --features kv-turboquant --target-dir "$work/check" 2>&1 | tail -1)
index=$(find "$work/check/debug/build" -name template-index.rs)
grep -c attention_turboquant_body "$(dirname "$index")"/recipe-nvidia-f32.ll
bash "$here/kernel-ir.sh" "$(dirname "$index")" "$source/recipe.rs" "$source/Cargo.toml" || fail=1
echo "== Qwen3 0.6B against llama.cpp over 4,096 positions, $(date +%r)"
bash "$here/flat.sh" || fail=1
exit $fail
