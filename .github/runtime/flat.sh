#!/bin/bash
# Run branch of issue #1047, never merged: Qwen3 0.6B over 4,096 positions against llama.cpp's logits.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); bin=$PWD/target/release/recipe; work=$(mktemp -d); cd "$work"
tag=b10705; raw=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" || exit 2; }
mkdir -p include
fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz"
echo "12fa9a50893f7082c8f6f6d5f76506bbe602b67578a917fd80542a168ac3b0a8  llama.tar.gz" | sha256sum -c - || exit 2
tar -xzf llama.tar.gz
fetch include/llama.h "$raw/include/llama.h"
for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$raw/ggml/include/$header.h"; done
clang -std=c11 -O2 -march=native -Wall -Wextra -Iinclude -o llama-record "$here/llama-record.c" -L"llama-$tag" -lllama -lggml -lggml-base -Wl,-rpath,"$work/llama-$tag" || exit 2
fetch model.gguf https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf
echo "ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a  model.gguf" | sha256sum -c - || exit 2
export RECIPE_FORCE_CPU=1 COMPARE_GGUF=$work/model.gguf COMPARE_TEXT=$here/compare.txt COMPARE_IDS=$work/ids COMPARE_TOKENS=4097
"$bin" run "$here/ids.rs" --device cpu 2>&1 | tail -1
sed -i '4098,$d' ids; wc -l ids
./llama-record model.gguf ids llama.bin "$(nproc)" "llama-$tag" || exit 2
for config in recipe llamacpp; do echo "== precision $config against llama.cpp"; RECIPE_CONFIG=$config RECIPE_REFERENCE=$work/llama.bin "$bin" run "$here/compare.rs" --device cpu 2>&1; done
echo "flat.sh is done"
