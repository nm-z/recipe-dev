#!/bin/bash
# Run branch of issue #679, never merged: layers 2 and 3 of Qwen3.8-Flash-Next, a delta layer and a sparse attention
# with its trained indexer, between the embedding and the output of the same file. Recipe against llama.cpp.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)/run679
manifest=$PWD
out=$PWD/evidence/real
work=$(mktemp -d)
tag=b13595
export RECIPE_FORCE_CPU=1
mkdir -p "$out"
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" && { [ -z "${3:-}" ] || echo "$3  $1" | sha256sum -c --quiet -; }; }
rustc --edition=2024 -O "$here/qsa.rs" --extern "recipe=$manifest/target/release/librecipe.rlib" -L "dependency=$manifest/target/release/deps" -o "$work/qsa" || exit 0
rustc --edition=2024 -O "$here/slice.rs" -o "$work/slice" || exit 0
cd "$work" && mkdir -p include && df -h . && free -g && nproc
name=https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF/resolve/be60321be4a38386344b529db0153382a2d31a5b/UD-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S
range() { curl -fsSL --retry 5 --retry-all-errors -r "$2-$(($2 + $3 - 1))" -o "$1" "$name-00002-of-00003.gguf" && [ "$(stat -c %s "$1")" = "$3" ]; }
source=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag
SECONDS=0
parts=()
( fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz" a7a16bb3e3af3a8a4e88c279bc6b7edcb3de1b3d1246dc021cc6a6b147eb03fc && tar -xzf llama.tar.gz ) & parts+=($!)
fetch first.gguf "$name-00001-of-00003.gguf" 88a1420825a9304063e882ada29d438263617f51ac8923d438d927496693bafd & parts+=($!)
range output 0 364616800 & parts+=($!)
range embedding 29164755040 437043200 & parts+=($!)
range layers 31683489632 2204865408 & parts+=($!)
fetch text.md "$source/README.md" & parts+=($!)
fetch include/llama.h "$source/include/llama.h" & parts+=($!)
for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$source/ggml/include/$header.h" & parts+=($!); done
for part in "${parts[@]}"; do wait "$part" || { echo "a download failed"; exit 0; }; done
echo "fetched in $SECONDS s"
clang -std=c11 -O2 -Wall -Wextra -Iinclude -o llama-ids "$here/llama-ids.c" -L"llama-$tag" -lllama -lggml -lggml-base -lm -Wl,-rpath,"$work/llama-$tag" || exit 0
cut_file() { SLICE_BUDGET=$1 ./slice first.gguf output real.gguf 2 output:0 embedding:29164755040 layers:31683489632; }
one() { # label profile ids prefill greedy seconds
	local limit=$6
	{
		RECIPE_CONFIG=$2 QSA_MODE="follow $work/real.gguf $work/$3 $work/record $4 $5" timeout "$limit" ./qsa && ./llama-ids real.gguf record "$(nproc)" "$work/llama-$tag"
		echo "exit $?"
	} > "$out/$1-$2.log" 2>&1
	rm -f record
	echo "== $1 $2 after $SECONDS s"; grep -vE '^unread' "$out/$1-$2.log" | cut -c1-400 | tail -n 14
}
cut_file 64 || exit 0
./llama-ids ids real.gguf text.md ids-448 448 && ./llama-ids ids real.gguf text.md ids-3008 3008 || exit 0
one budget-64 recipe ids-448 384 64 300
one budget-64 llamacpp ids-448 384 64 300
cut_file 2048 || exit 0
one trained recipe ids-3008 2944 64 600
one trained llamacpp ids-3008 2944 64 600
exit 0
