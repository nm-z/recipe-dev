#!/bin/bash
# Run branch of issue #1047, never merged: scores a fixed text and compares the logits.
# Usage: compare.sh TOKENS MODEL...	each a name of the corpus table
# COMPARE_BITS	key-value cache widths of kv-turboquant builds to hold against the build with the standard cache
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tokens=$1; shift
source=$PWD
work=$(mktemp -d)
bin=$(realpath target/release/recipe)
step() { echo "== $*"; }
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" && { [ -z "${3:-}" ] || echo "$3  $1" | sha256sum -c --quiet -; }; }
row() { awk -v name="$1" '$1 == name' <<'TABLE'
llama-3.2-1b-q4 bartowski/Llama-3.2-1B-Instruct-GGUF Llama-3.2-1B-Instruct-Q4_K_M.gguf 6f85a640a97cf2bf5b8e764087b1e83da0fdb51d7c9fab7d0fece9385611df83
qwen3-0.6b-q4 unsloth/Qwen3-0.6B-GGUF Qwen3-0.6B-Q4_K_M.gguf ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a
rnj-1-q4 lmstudio-community/rnj-1-instruct-GGUF rnj-1-instruct-Q4_K_M.gguf 20db36d08f35e2fd83a8214787c22e9a7e74765c6d3fee65698a5e60d870ad26
TABLE
}
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1), memory $(free -g | awk '/^Mem/{print $2}') GB, disk $(df -h --output=avail "$work" | tail -1)"
declare -A builds=()
for bits in ${COMPARE_BITS:-}; do
	step "build kv-turboquant at $bits bits"
	mkdir -p "$work/source-$bits"
	tar -C "$source" --exclude=./target --exclude=./data --exclude=./.git -cf - . | tar -C "$work/source-$bits" -xf -
	sed -i "s/^kv-turboquant-bits = .*/kv-turboquant-bits = $bits/" "$work/source-$bits/Cargo.toml"
	(cd "$work/source-$bits" && cargo build --release --lib --bin recipe --features kv-turboquant 2>&1 | tail -3) || exit 1
	builds[$bits]=$work/source-$bits/target/release/recipe
	mkdir -p "$work/suite-$bits"
	RECIPE_FORCE_CPU=1 RECIPE_SUITE_GROUP=kv-turboquant RECIPE_SUITE_ROOT=$here RECIPE_SUITE_WORK=$work/suite-$bits RECIPE_EVIDENCE=$work/suite-$bits/evidence.json \
		"${builds[$bits]}" "$here/suite.rs" 2>&1 | grep 'turboquant_attention\|panicked\|error\|KV TURBO'
done
cd "$work" || exit 2
tag=b10705
if [ -z "${COMPARE_BITS:-}" ]; then
	raw=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag
	mkdir -p include
	fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz" 12fa9a50893f7082c8f6f6d5f76506bbe602b67578a917fd80542a168ac3b0a8 && tar -xzf llama.tar.gz || exit 2
	fetch include/llama.h "$raw/include/llama.h" || exit 2
	for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$raw/ggml/include/$header.h" || exit 2; done
	clang -std=c11 -O2 -march=native -Wall -Wextra -Iinclude -o llama-record "$here/llama-record.c" -L"llama-$tag" -lllama -lggml -lggml-base -Wl,-rpath,"$work/llama-$tag" || exit 2
fi
export RECIPE_FORCE_CPU=1 COMPARE_TEXT=$here/compare.txt COMPARE_TOKENS=$tokens COMPARE_IDS=$work/ids
score() { local program=$1; shift; SECONDS=0; env "$@" "$program" run "$here/compare.rs" --device cpu 2>&1; echo "ended with $? after $SECONDS s"; }
for name; do
	read -r _ repository file sum <<< "$(row "$name")"
	step "$name"
	fetch "$file" "https://huggingface.co/$repository/resolve/main/$file" "$sum" || exit 2
	export COMPARE_GGUF=$work/$file
	step "$name: record"
	score "$bin" RECIPE_REFERENCE_WRITE="$work/recipe.bin"
	if [ -z "${COMPARE_BITS:-}" ]; then
		step "$name: the same run again"
		score "$bin" RECIPE_REFERENCE="$work/recipe.bin"
		rm -f recipe.bin
		SECONDS=0
		./llama-record "$file" ids llama.bin "$(nproc)" "llama-$tag"
		echo "llama.cpp ended with $? after $SECONDS s"
		for config in ${COMPARE_CONFIGS:-recipe}; do
			step "$name: precision $config against llama.cpp"
			score "$bin" RECIPE_CONFIG="$config" RECIPE_REFERENCE="$work/llama.bin"
		done
	else
		for bits in $COMPARE_BITS; do
			step "$name: kv-turboquant at $bits bits"
			score "${builds[$bits]}" RECIPE_REFERENCE="$work/recipe.bin"
		done
	fi
	rm -f recipe.bin llama.bin "$file"
done
echo "compare.sh is done"
