#!/bin/bash
# Run branch of issue #1092, never merged. Why does the tiled attention body not end on an RTX 2050?
# 1. The corpus program of murky and of murky with patches/steps.diff, both with the NVIDIA backend.
# 2. The module that did not end (modules/parts), as it was and with nothing changed but convergent on its kernel functions (#1154).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$PWD
out=$root/evidence/gpu
work=$(mktemp -d)
mkdir -p "$out" /opt/cuda
pacman -S --noconfirm --needed patch > "$work/pacman.log" 2>&1
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
for name in now steps; do
	mkdir -p "$work/$name/data"
	tar -cf - --exclude=./target --exclude=./data --exclude=./evidence . | tar -xf - -C "$work/$name"
done
(cd "$work/steps" && patch -p1 --no-backup-if-mismatch < "$here/patches/steps.diff")
for name in now steps; do
	(
		cd "$work/$name" && cargo build --release --lib --bin recipe 2>&1 | tail -n 1
		rustc --edition=2024 -C strip=symbols "$here/corpus.rs" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$out/corpus-$name" && echo "program $name"
	) > "$work/$name.build" 2>&1 &
done
wait
cat "$work/now.build" "$work/steps.build"
one() { # MODULE NAME
	clang -target nvptx64-nvidia-cuda -march=sm_86 --cuda-feature=+ptx71 -O2 -emit-llvm -c -x ir "$1" -Xclang -mlink-builtin-bitcode -Xclang /opt/cuda/nvvm/libdevice/libdevice.10.bc -o "$work/$2.bc"
	llc -mtriple=nvptx64-nvidia-cuda -mcpu=sm_86 -mattr=+ptx71 -O2 -o "$out/$2.sm_86.ptx" "$work/$2.bc"
	/opt/cuda/bin/ptxas -arch=sm_86 -O3 -c -o "$work/$2.o" "$out/$2.sm_86.ptx"
	/opt/cuda/bin/nvlink -arch=sm_86 "$work/$2.o" -o "$out/$2.sm_86.cubin"
	echo "$2: $(grep -c 'bar.sync' "$out/$2.sm_86.ptx") bar.sync, $(grep -c 'shfl.sync' "$out/$2.sm_86.ptx") shfl.sync, $(grep -c 'warp.sync\|bar.warp' "$out/$2.sm_86.ptx") warp syncs, $(grep -c '^\.func' "$out/$2.sm_86.ptx") functions"
}
# plain: as it did not end. convergent: #1154. fences: the grid barrier of #1160. both: these two. without: no tiled attention call.
for name in plain convergent fences both without; do
	gzip -dc "$here/modules/$name.ll.gz" > "$work/$name.ll"
	one "$work/$name.ll" "$name"
done
ls -l "$out"
