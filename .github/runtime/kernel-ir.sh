#!/bin/bash
# Run branch of issue #1079, never merged. In place of the kernel check:
# 1. the kernel templates of all three backends, with the device libraries of both vendors
# 2. Gemma 3 for 1024 steps: Recipe, llama.cpp on the file, and llama.cpp on the same weights unpacked to fp32, all on the same ids
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$PWD
export CORPUS_WORK=/tmp/reference CORPUS_OUT=$root/evidence
mkdir -p "$CORPUS_WORK" "$CORPUS_OUT"
df -h /tmp | tail -1; free -g | sed -n 2p

kernels() (
	set -e
	nvcc=cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
	pacman -S --noconfirm --needed rocm-device-libs > /dev/null
	mkdir -p /opt/rocm/lib/llvm/bin /opt/cuda
	[ -e /opt/rocm/lib/llvm/bin/clang ] || ln -s /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
	curl -fsSL --retry 5 --retry-all-errors "https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/$nvcc" -o /tmp/nvcc.tar.xz
	echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
	tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
	CARGO_TARGET_DIR=/tmp/kernels cargo check -q --lib --bin recipe 2>&1 | grep -E '^error|^warning: build' || true
	index=$(find /tmp/kernels -name template-index.rs)
	echo "build output $index"
	timeout 600 bash "$here/kernel-modules.sh" "$(dirname "$index")" recipe.rs Cargo.toml
	for name in attention_visible attention_forward_step_body attention_forward_matrix_body; do
		echo "$name: $(grep -l "@$name(" "$(dirname "$index")"/recipe-*.ll | wc -l) templates"
	done
)

sed 's/^\trm -f record$/\t[ ! -f record ] || mv record "kept-$name"/' "$here/corpus.sh" > "$here/corpus-keep.sh"
grep -c 'kept-' "$here/corpus-keep.sh"
llama=$CORPUS_WORK/llama-b10705
prompt="The capital of France is"
bound() { # MODEL RECORD NAME
	echo "-- $3"
	BOUND_STEPS=$CORPUS_OUT/$3.tsv "$CORPUS_WORK/llama-bound" "$1" "$2" "$prompt" "$(nproc)" "$llama" 2>&1 | grep -v 'input ids'
}
compare() { # NAME FILE PROFILE...
	local name=$1 file=$CORPUS_WORK/$2 plain=$CORPUS_WORK/plain.gguf record=$CORPUS_WORK/kept-$1 config
	shift 2
	for config; do
		CORPUS_CONFIG=$config BOUND_STEPS=$CORPUS_OUT/$name-$config-file.tsv bash "$here/corpus-keep.sh" "$name"
		[ -f "$record" ] || continue
		[ -f "$plain" ] || LD_LIBRARY_PATH=$llama "$llama/llama-quantize" --allow-requantize "$file" "$plain" F32 > quantize.log 2>&1 || { tail -5 quantize.log; return 1; }
		BOUND_WRITE=$CORPUS_WORK/plain-record bound "$plain" "$record" "$name-$config-fp32"
		rm -f "$record"
		bound "$file" "$CORPUS_WORK/plain-record" "$name-$config-llama"
		rm -f "$CORPUS_WORK/plain-record"
		echo "steps where one of the three pairs differs by over 8 % of the range ($name, $config profile)"
		printf 'step\tRecipe-file\tRecipe-fp32\tfp32-file\ttoken\tRecipe\tllama file\trange\tmean\trms\n'
		paste "$CORPUS_OUT/$name-$config-file.tsv" "$CORPUS_OUT/$name-$config-fp32.tsv" "$CORPUS_OUT/$name-$config-llama.tsv" | awk -F'\t' -v OFS='\t' 'NR > 1 && ($2 > 8 || $10 > 8 || $18 > 8) { print $1, $2, $10, $18, $3, $4, $5, $6, $7, $8 }'
	done
	rm -f "$plain" "$file"
}
compare gemma-3-1b-q8 gemma-3-1b-it-Q8_0.gguf recipe llamacpp
compare gemma-3-1b-q4 gemma-3-1b-it-Q4_K_M.gguf recipe
echo "== kernels"; SECONDS=0
kernels; echo "kernels ended with $? after $SECONDS s"
exit 0
