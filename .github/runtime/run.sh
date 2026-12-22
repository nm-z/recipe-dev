#!/bin/bash
# Run branch of issue #1092, never merged: compiles modules/NAME.sm_VERSION.ll with Recipe's flags for the NVIDIA card.
# evidence/gpu/NAME.sm_VERSION.ptx is what a cache folder takes as its artifact when no assembler is on the machine.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/evidence/gpu
mkdir -p "$out" /opt/cuda
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
one() {
	name=$(basename "$1" .ll.gz)
	target=${name##*.}
	gzip -dc "$1" > "/tmp/$name.ll"
	start=$(date +%s%N)
	clang -target nvptx64-nvidia-cuda -march="$target" --cuda-feature=+ptx71 -O2 -emit-llvm -c -x ir "/tmp/$name.ll" -Xclang -mlink-builtin-bitcode -Xclang /opt/cuda/nvvm/libdevice/libdevice.10.bc -o "/tmp/$name.bc"
	middle=$(date +%s%N)
	llc -mtriple=nvptx64-nvidia-cuda -mcpu="$target" -mattr=+ptx71 -O2 -o "$2/$name.ptx" "/tmp/$name.bc"
	coded=$(date +%s%N)
	/opt/cuda/bin/ptxas -arch="$target" -O3 -c -o "/tmp/$name.o" "$2/$name.ptx"
	/opt/cuda/bin/nvlink -arch="$target" "/tmp/$name.o" -o "$2/$name.cubin"
	echo "$name: clang $(((middle - start) / 1000000)) ms, llc $(((coded - middle) / 1000000)) ms, ptxas and nvlink $((($(date +%s%N) - coded) / 1000000)) ms, $(stat -c %s "/tmp/$name.ll") bytes of module, $(stat -c %s "$2/$name.ptx") bytes of PTX"
}
for module in "$here"/modules/*.ll.gz; do one "$module" "$out"; done
ls -l "$out"
# The same prompt on the processor, for a comparison with the card: prompt, 32 greedy steps, all logits.
model=/tmp/qwen3.5.gguf
curl -fsSL --retry 5 -o "$model" https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/main/Qwen3.5-0.8B-Q4_K_M.gguf
echo "bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517  $model" | sha256sum -c -
printf 'The capital of France is' > /tmp/prompt
RECIPE_CORPUS_GGUF=$model RECIPE_CORPUS_STEPS=32 RECIPE_CORPUS_NODES=$out/cpu.nodes RECIPE_REFERENCE_WRITE=$out/cpu.record \
	RNJ_PROMPT_FILE=/tmp/prompt RNJ_RAW_PROMPT=1 RECIPE_FORCE_CPU=1 ./target/release/recipe run "$here/corpus.rs" --device cpu --ctx 128 | tail -n 14
gzip -9 "$out/cpu.record"
ls -l "$out"
