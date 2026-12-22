#!/bin/bash
# Run branch of issue #262, never merged: turns programs/NAME.sm_VERSION.ll into evidence/ptx/NAME.sm_VERSION.ptx with the
# flags of compile_native_artifact_within, and with the zero byte that Recipe puts at the end.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=$PWD/evidence/ptx; mkdir -p "$out" /tmp/nvcc
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
tar -xJf /tmp/nvcc.tar.xz -C /tmp/nvcc --strip-components=1
for module in "$here"/programs/*.sm_*.ll; do
	name=$(basename "$module" .ll); target=${name##*.}
	clang -target nvptx64-nvidia-cuda -march="$target" --cuda-feature=+ptx71 -O2 -emit-llvm -c -x ir "$module" -Xclang -mlink-builtin-bitcode -Xclang /tmp/nvcc/nvvm/libdevice/libdevice.10.bc -o "/tmp/$name.bc"
	llc -mtriple=nvptx64-nvidia-cuda -mcpu="$target" -mattr=+ptx71 -O2 -o "$out/$name.ptx" "/tmp/$name.bc"
	# The assembler reads it once, so a fault shows here and not on the card.
	/tmp/nvcc/bin/ptxas -arch="$target" -O3 -c -o "/tmp/$name.o" "$out/$name.ptx"
	printf '\0' >> "$out/$name.ptx"
done
ls -la "$out"
