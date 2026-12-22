#!/bin/bash
# Run branch of issue #1047, never merged: how far llama.cpp's own quantized caches move the same two models on the same text.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(realpath target/release/recipe)
work=$(mktemp -d); cd "$work"
tag=b10705; raw=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" || exit 2; }
mkdir -p include
fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz"
echo "12fa9a50893f7082c8f6f6d5f76506bbe602b67578a917fd80542a168ac3b0a8  llama.tar.gz" | sha256sum -c - || exit 2
tar -xzf llama.tar.gz
fetch include/llama.h "$raw/include/llama.h"
for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$raw/ggml/include/$header.h"; done
clang -std=c11 -O2 -march=native -Wall -Wextra -Iinclude -o llama-cache "$here/llama-cache.c" -L"llama-$tag" -lllama -lggml -lggml-base -lm -Wl,-rpath,"$work/llama-$tag" || exit 2
for model in unsloth/Qwen3-0.6B-GGUF/Qwen3-0.6B-Q4_K_M.gguf bartowski/Llama-3.2-1B-Instruct-GGUF/Llama-3.2-1B-Instruct-Q4_K_M.gguf; do
	file=$(basename "$model"); repository=$(dirname "$model")
	fetch "$file" "https://huggingface.co/$repository/resolve/main/$file"
	echo "== $file"
	COMPARE_GGUF=$work/$file COMPARE_TOKENS=513 COMPARE_TEXT=$here/compare.txt COMPARE_IDS=$work/ids RECIPE_FORCE_CPU=1 "$bin" run "$here/compare.rs" --device cpu 2>&1 | grep '^score\|panicked'
	./llama-cache "$file" ids "$(nproc)" "llama-$tag" 2>&1
done
