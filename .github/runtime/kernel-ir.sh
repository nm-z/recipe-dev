#!/bin/bash
# The runs of issue #679, in the place of the kernel check on a branch that is never merged. The linux/cpu job calls it
# in the built checkout. Every step leaves its log and its exit code in evidence/run679; none of them ends the job.
# Builds and comparisons that do not depend on each other run side by side; the step rates run alone at the end.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)/run679
manifest=$PWD
out=$PWD/evidence/run679
work=$(mktemp -d)
base=a59de4b
tag=b13595
tag_sha256=a7a16bb3e3af3a8a4e88c279bc6b7edcb3de1b3d1246dc021cc6a6b147eb03fc
export RECIPE_FORCE_CPU=1
mkdir -p "$out"
step() {
	local name=$1 code start=$SECONDS; shift
	"$@" > "$out/$name.log" 2>&1; code=$?
	printf '%s\t%s\t%s s\n' "$name" "$code" "$((SECONDS - start))" >> "$out/result.tsv"
	return $code
}
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" && { [ -z "${3:-}" ] || echo "$3  $1" | sha256sum -c --quiet -; }; }
recipe=$manifest/target/release/recipe
old=$work/before/target/release/recipe
# The programs are compiled once and then started directly, each with its own precision table.
compile() { rustc --edition=2024 -O "$2" --extern "recipe=$1/release/librecipe.rlib" -L "dependency=$1/release/deps" -o "$3"; }
qsa() { QSA_MODE=$2 RECIPE_CONFIG=$1 "$work/qsa"; }
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1)" | tee "$out/machine.txt"

llama() {
	cd "$work" && mkdir -p include && fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz" "$tag_sha256" && tar -xzf llama.tar.gz || return 2
	local source=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag header
	fetch include/llama.h "$source/include/llama.h" || return 2
	for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$source/ggml/include/$header.h" || return 2; done
	clang -std=c11 -O2 -Wall -Wextra -Iinclude -o llama-ids "$here/llama-ids.c" -L"llama-$tag" -lllama -lggml -lggml-base -lm -Wl,-rpath,"$work/llama-$tag"
}
before() {
	git init -q "$work/before" && cd "$work/before" && git sparse-checkout set --no-cone '/*' '!/data/' && git fetch -q --filter=blob:none https://github.com/nm-z/recipe-dev.git murky && git checkout -q "$base" \
		&& cargo build --release --lib --bin recipe && compile "$work/before/target" "$here/rate.rs" "$work/rate-before" && compile "$work/before/target" "$here/qsa.rs" "$work/qsa-before"
}
# The kernels of the cards: build.rs writes their templates only where it finds the tools.
cards() {
	pacman -S --noconfirm --needed rocm-device-libs && mkdir -p /opt/rocm/lib/llvm/bin /opt/cuda && ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang || return 2
	fetch "$work/nvcc.tar.xz" https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz 7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681 || return 2
	tar -xJf "$work/nvcc.tar.xz" -C /opt/cuda --strip-components=1 || return 2
	CARGO_TARGET_DIR=$work/cards cargo build --release --lib || return 2
	local template
	template=$(find "$work/cards/release/build" -path '*/out/recipe-amd*.ll' | head -1) && [ -n "$template" ] || { echo "no template for the cards was written"; return 2; }
	ls "$(dirname "$template")"
	bash "$here/kernel-ir.sh" "$(dirname "$template")" recipe.rs Cargo.toml; echo "templates ended with $?"
	# The module of a whole model for one card: the stand-in driver names the card and runs nothing, so only the compiler's verdict counts.
	clang -O1 -shared -fPIC -o "$work/libhsa-runtime64.so.1" "$here/hsa.c" -ldl && compile "$work/cards" "$here/rate.rs" "$work/rate-cards" || return 2
	local keep modules
	for keep in "" 0; do
		mkdir -p "$work/home$keep"
		env -u RECIPE_FORCE_CPU HOME="$work/home$keep" RATE_CASE=issue ${keep:+RATE_KEEP=$keep} RECIPE_CONFIG=recipe RECIPE_DEVICE=amd0 LD_LIBRARY_PATH="$work" LD_PRELOAD="$work/libhsa-runtime64.so.1" \
			FAKE_WAVE=32 FAKE_CUS=54 FAKE_PROPERTIES="$here/properties-gfx1101" timeout 600 "$work/rate-cards" 2>&1 | tail -n 5 | cut -c1-400
		modules=$(find "$work/home$keep/.cache/recipe/native" -type f ! -name '*.ll' -size +4k 2>/dev/null | wc -l)
		echo "gfx1101 module, keep '${keep:-4}': $modules compiled files"
	done
}

step llama llama &
step before-build before &
step cards cards &
step compile-rate compile "$manifest/target" "$here/rate.rs" "$work/rate-after" &
step compile-qsa compile "$manifest/target" "$here/qsa.rs" "$work/qsa"
step write qsa recipe "write $work"
wait

# Each of these is one Recipe or llama.cpp process on all processors, so two run at a time.
reference() {
	local model=$1 config=$2 given=$3 greedy=$4 name=$1-$2-$3
	step "record-$name" qsa "$config" "record $work/$model.gguf $work/$name $given $greedy" && step "llama-$name" "$work/llama-ids" "$work/$model.gguf" "$work/$name" 2 "$work/llama-$tag"
}
{
	for model in dense qsa mixed; do reference $model recipe 448 64; done
	for model in dense qsa mixed; do reference $model stored 448 64; done
	reference qsa recipe 8 504
	step equal-recipe qsa recipe "equal $work/cover.gguf $work/dense.gguf"
	step splits-qsa-recipe qsa recipe "splits $work/qsa.gguf"
} &
{
	for model in dense qsa mixed; do reference $model llamacpp 448 64; done
	step equal-llamacpp qsa llamacpp "equal $work/cover.gguf $work/dense.gguf"
	step splits-qsa-llamacpp qsa llamacpp "splits $work/qsa.gguf"
	step splits-mixed-recipe qsa recipe "splits $work/mixed.gguf"
	step splits-dense-recipe qsa recipe "splits $work/dense.gguf"
	step bound-after qsa recipe "bound $work/dense.gguf"
	step bound-before env RECIPE_CONFIG=recipe QSA_MODE="bound $work/dense.gguf" "$work/qsa-before"
}
wait
step before-file-model env RECIPE_CONFIG=recipe QSA_MODE="splits $work/qsa.gguf" "$work/qsa-before"
for side in before after; do
	[ $side = before ] && program=$old || program=$recipe
	step "$side-suite-indexer" env RECIPE_SUITE_ROOT="$manifest/.github/runtime" RECIPE_SUITE_WORK="$work/suite-$side" RECIPE_EVIDENCE="$work/suite-$side.json" \
		"$program" run "$manifest/.github/runtime/suite.rs" --device cpu --cfg check64 -- --indexer
done
export RECIPE_CONFIG=check64
for round in 1 2; do
	for side in before after; do
		step "rate-issue-indexed-$side-$round" env RATE_CASE=issue "$work/rate-$side"
		step "rate-issue-dense-$side-$round" env RATE_CASE=issue RATE_KEEP=0 "$work/rate-$side"
	done
done
for side in before after; do step "rate-long-indexed-$side" env RATE_CASE=long "$work/rate-$side"; done
step rate-long-dense-after env RATE_CASE=long RATE_KEEP=0 "$work/rate-after"
cat "$out/result.tsv"
tail -n 12 "$out"/*.log | cut -c1-500
exit 0
