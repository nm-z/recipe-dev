#!/bin/bash
# Run branch of #1109, never merged. It is the script of run/1044-gpu-programs: Recipe with the AMD and NVIDIA templates, which the linux/cpu job
# leaves out because their tools are absent, and hands the programs out in the artifact recipe-linux-cpu:
#	evidence/gpu/recipe	the launcher
#	evidence/gpu/NAME	one program for suite.rs, corpus.rs where it exists, and each script in .github/runtime/programs/
#	evidence/gpu/NAME.*	for each module .github/runtime/programs/NAME.ll what the device loads, compiled with Recipe's flags:
#				NAME.gfxVERSION.ll becomes .hsaco, NAME.sm_VERSION.ll becomes .ptx and .cubin
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/evidence/gpu
mkdir -p "$out" /opt/rocm/lib/llvm/bin /opt/cuda
pacman -S --noconfirm --needed rocm-device-libs > "$out/pacman.log" 2>&1
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
export CARGO_TARGET_DIR=/tmp/gpu
cargo build --release --lib --bin recipe
find /tmp/gpu/release/build -name 'recipe-*.ll' -printf '%f\n' | sed -n 's/^recipe-\(amd\|cpu\|nvidia\).*\.ll$/\1/p' | sort | uniq -c
cp /tmp/gpu/release/recipe "$out/"
shopt -s nullglob
for script in "$here/suite.rs" "$here"/corpus.rs "$here"/programs/*.rs; do
	[ -e "$script" ] || continue
	rustc --edition=2024 "$script" --extern recipe=/tmp/gpu/release/librecipe.rlib -L dependency=/tmp/gpu/release/deps -o "$out/$(basename "$script" .rs)"
done
bitcode=/opt/rocm/amdgcn/bitcode
for module in "$here"/programs/*.ll; do
	name=$(basename "$module" .ll)
	target=${name##*.}
	case $target in
		gfx*)
			libraries=()
			for library in ocml ockl oclc_abi_version_600 oclc_finite_only_off oclc_unsafe_math_off "oclc_isa_version_${target#gfx}"; do libraries+=(-Xclang -mlink-builtin-bitcode -Xclang "$bitcode/$library.bc"); done
			clang -target amdgcn-amd-amdhsa -mcpu="$target" -O3 -nogpulib -mllvm -amdgpu-long-branch-factor=0 "${libraries[@]}" "$module" -o "$out/$name.hsaco"
			;;
		sm_*)
			clang -target nvptx64-nvidia-cuda -march="$target" --cuda-feature=+ptx71 -O2 -emit-llvm -c -x ir "$module" -Xclang -mlink-builtin-bitcode -Xclang /opt/cuda/nvvm/libdevice/libdevice.10.bc -o "/tmp/$name.bc"
			llc -mtriple=nvptx64-nvidia-cuda -mcpu="$target" -mattr=+ptx71 -O2 -o "$out/$name.ptx" "/tmp/$name.bc"
			/opt/cuda/bin/ptxas -arch="$target" -O3 -c -o "/tmp/$name.o" "$out/$name.ptx"
			/opt/cuda/bin/nvlink -arch="$target" "/tmp/$name.o" -o "$out/$name.cubin"
			;;
	esac
done
ls -la "$out"
# The weight holder alone with this build, and the two models of its checks for a run on a card.
# held-3.gguf is written once and deleted at the end; the link keeps it.
work=/tmp/weights
mkdir -p "$work"
(until ln "$work/held-3.gguf" /tmp/held-3.gguf 2> /dev/null; do sleep 0.2; done) &
link=$!
RECIPE_FORCE_CPU=1 RECIPE_SUITE_GROUP=weights RECIPE_SUITE_ROOT=$here RECIPE_SUITE_WORK=$work RECIPE_EVIDENCE=$out/weights.json RECIPE_BINARY=/tmp/gpu/release/recipe \
	timeout 600 "$out/suite" > "$out/weights.log" 2>&1 && echo "weight holder checks passed" || echo "weight holder checks ended with $?"
kill "$link" 2> /dev/null || true
grep -E 'WEIGHTS PASS|passed|panicked|failed' "$out/weights.log" | head -40 || true
for model in "$work/held-lookup.gguf" /tmp/held-3.gguf; do [ ! -e "$model" ] || gzip -c "$model" > "$out/$(basename "$model").gz"; done
ls -la "$out"
