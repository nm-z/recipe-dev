#!/bin/bash
# Run branch of issue #679, never merged: small qwen4exp files, each decoded by Recipe one token at a time and by llama.cpp in batches.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)/run679
manifest=$PWD
out=$PWD/evidence/llama
work=$(mktemp -d)
tag=b13595
tag_sha256=a7a16bb3e3af3a8a4e88c279bc6b7edcb3de1b3d1246dc021cc6a6b147eb03fc
export RECIPE_FORCE_CPU=1
mkdir -p "$out"
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" && { [ -z "${3:-}" ] || echo "$3  $1" | sha256sum -c --quiet -; }; }
rustc --edition=2024 -O "$here/qsa.rs" --extern "recipe=$manifest/target/release/librecipe.rlib" -L "dependency=$manifest/target/release/deps" -o "$work/qsa" || exit 0
cd "$work" && mkdir -p include && fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz" "$tag_sha256" && tar -xzf llama.tar.gz || exit 0
source=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag
fetch include/llama.h "$source/include/llama.h"
for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$source/ggml/include/$header.h"; done
clang -std=c11 -O2 -Wall -Wextra -Iinclude -o llama-ids "$here/llama-ids.c" -L"llama-$tag" -lllama -lggml -lggml-base -lm -Wl,-rpath,"$work/llama-$tag" || exit 0
QSA_MODE="write $work" ./qsa
one() { # model profile given greedy
	local name=$1-$2-$3
	{ RECIPE_CONFIG=$2 QSA_MODE="record $work/$1.gguf $work/$name $3 $4" ./qsa && ./llama-ids "$1.gguf" "$name" 2 "$work/llama-$tag"; } > "$out/$name.log" 2>&1
	printf '%s\t%s\n' "$name" "$?" >> "$out/result.tsv"
}
( for model in last-qsa many-qsa qsa still-qsa; do one $model stored 448 64; done; one many-qsa stored 8 504; one last-qsa stored 8 504 ) &
( for model in many-qsa qsa; do one $model recipe 448 64; one $model recipe 8 504; done; one many-still recipe 8 504; one only-delta recipe 128 0 ) &
wait
# The profile llamacpp by parts: where its distance from llama.cpp comes from.
( for part in streams flat attention indexed; do one only-$part llamacpp 128 0; done; one dense llamacpp 448 64 ) &
( for part in delta experts shared; do one only-$part llamacpp 128 0; done; one many-qsa llamacpp 448 64 ) &
wait
cat "$out/result.tsv"; grep -hE '^llama|^ties|at position' "$out"/*.log | sed "s#$work/##g"
exit 0
