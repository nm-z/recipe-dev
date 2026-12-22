#!/bin/bash
# Run branch of issue #1047, never merged: rnj-1.rs of the repository over a fixed text, against llama.cpp's logits and against itself.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); source=$PWD; bin=$PWD/target/release/recipe; work=$(mktemp -d); cd "$work"
tag=b10705; raw=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" || exit 2; }
mkdir -p include
fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz"
echo "12fa9a50893f7082c8f6f6d5f76506bbe602b67578a917fd80542a168ac3b0a8  llama.tar.gz" | sha256sum -c - || exit 2
tar -xzf llama.tar.gz
fetch include/llama.h "$raw/include/llama.h"
for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$raw/ggml/include/$header.h"; done
clang -std=c11 -O2 -march=native -Wall -Wextra -Iinclude -o llama-record "$here/llama-record.c" -L"llama-$tag" -lllama -lggml -lggml-base -Wl,-rpath,"$work/llama-$tag" || exit 2
fetch rnj.gguf https://huggingface.co/lmstudio-community/rnj-1-instruct-GGUF/resolve/main/rnj-1-instruct-Q4_K_M.gguf
echo "20db36d08f35e2fd83a8214787c22e9a7e74765c6d3fee65698a5e60d870ad26  rnj.gguf" | sha256sum -c - || exit 2
export RECIPE_FORCE_CPU=1 COMPARE_GGUF=$work/rnj.gguf COMPARE_TEXT=$here/rnj.txt COMPARE_IDS=$work/ids RECIPE_INPUT=$work/rnj.gguf RNJ_PROMPT_FILE=$here/rnj.txt RECIPE_SCORE=1
"$bin" run "$here/ids.rs" --device cpu 2>&1 | tail -3
./llama-record rnj.gguf ids llama.bin "$(nproc)" "llama-$tag" || exit 2
for config in recipe llamacpp; do
	SECONDS=0
	echo "== rnj-1.rs, precision $config, against llama.cpp"
	RECIPE_REFERENCE=$work/llama.bin "$bin" run "$source/rnj-1.rs" --device cpu --cfg "$config" 2>&1 | grep '^total\|^compare\|panicked\|^error\|^peak'
	echo "ended with ${PIPESTATUS[0]} after $SECONDS s"
done
echo "rnj.sh is done"
