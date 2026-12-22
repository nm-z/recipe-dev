#!/bin/bash
# The runs of issue #679, in the place of the kernel check on a branch that is never merged. The linux/cpu job calls it
# in the built checkout. Every step leaves its log and its exit code in evidence/run679; none of them ends the job.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)/run679
manifest=$PWD
out=$PWD/evidence/run679
work=$(mktemp -d)
base=2019a68
tag=b13595
tag_sha256=a7a16bb3e3af3a8a4e88c279bc6b7edcb3de1b3d1246dc021cc6a6b147eb03fc
mkdir -p "$out"
step() {
	local name=$1 code; shift
	SECONDS=0
	"$@" > "$out/$name.log" 2>&1; code=$?
	printf '%s\t%s\t%s s\n' "$name" "$code" "$SECONDS" | tee -a "$out/result.tsv"
	tail -n 25 "$out/$name.log" | cut -c1-600
}
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" && { [ -z "${3:-}" ] || echo "$3  $1" | sha256sum -c --quiet -; }; }
run() { local recipe=$1 config=$2; shift 2; nice -n 0 env RECIPE_FORCE_CPU=1 "$recipe" run "$@" --device cpu --cfg "$config"; }
qsa() { QSA_MODE=$2 run "$recipe" "$1" "$here/qsa.rs"; }
recipe=$PWD/target/release/recipe
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1)" | tee "$out/machine.txt"

# llama.cpp and the small models
llama() {
	cd "$work" && mkdir -p include && fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz" "$tag_sha256" && tar -xzf llama.tar.gz || return 2
	local source=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag header
	fetch include/llama.h "$source/include/llama.h" || return 2
	for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$source/ggml/include/$header.h" || return 2; done
	clang -std=c11 -O2 -Wall -Wextra -Iinclude -o llama-ids "$here/llama-ids.c" -L"llama-$tag" -lllama -lggml -lggml-base -lm -Wl,-rpath,"$work/llama-$tag"
}
step llama llama
step write qsa recipe "write $work"
for config in recipe llamacpp; do
	for model in dense qsa mixed; do
		step "record-$model-$config" qsa $config "record $work/$model.gguf $work/$model.$config 448 64"
		step "llama-$model-$config" "$work/llama-ids" "$work/$model.gguf" "$work/$model.$config" "$(nproc)" "$work/llama-$tag"
	done
	step "equal-$config" qsa $config "equal $work/cover.gguf $work/dense.gguf"
	step "splits-qsa-$config" qsa $config "splits $work/qsa.gguf"
	step "splits-mixed-$config" qsa $config "splits $work/mixed.gguf"
done
step record-greedy qsa recipe "record $work/qsa.gguf $work/greedy 8 504"
step llama-greedy "$work/llama-ids" "$work/qsa.gguf" "$work/greedy" "$(nproc)" "$work/llama-$tag"

# The default branch before the change, for its answers and its rate.
before() {
	git init -q "$work/before" && cd "$work/before" && git sparse-checkout set --no-cone '/*' '!/data/' && git fetch -q --filter=blob:none https://github.com/nm-z/recipe-dev.git murky && git checkout -q "$base" \
		&& cargo build --release --lib --bin recipe
}
step before-build before
old=$work/before/target/release/recipe
step before-file-model env QSA_MODE="splits $work/qsa.gguf" bash -c "RECIPE_FORCE_CPU=1 '$old' run '$here/qsa.rs' --device cpu"
for side in before after; do
	[ $side = before ] && program=$old || program=$recipe
	step "$side-suite-indexer" env RECIPE_SUITE_ROOT="$manifest/.github/runtime" RECIPE_SUITE_WORK="$work/suite-$side" RECIPE_EVIDENCE="$work/suite-$side.json" RECIPE_FORCE_CPU=1 \
		"$program" run "$manifest/.github/runtime/suite.rs" --device cpu --cfg check64 -- --indexer
done
for round in 1 2; do
	for side in before after; do
		[ $side = before ] && program=$old || program=$recipe
		step "rate-issue-indexed-$side-$round" env RATE_CASE=issue RECIPE_FORCE_CPU=1 "$program" run "$here/rate.rs" --device cpu --cfg check64
		step "rate-issue-dense-$side-$round" env RATE_CASE=issue RATE_KEEP=0 RECIPE_FORCE_CPU=1 "$program" run "$here/rate.rs" --device cpu --cfg check64
	done
done
for side in before after; do
	[ $side = before ] && program=$old || program=$recipe
	step "rate-long-indexed-$side" env RATE_CASE=long RECIPE_FORCE_CPU=1 "$program" run "$here/rate.rs" --device cpu --cfg check64
done
step rate-long-dense-after env RATE_CASE=long RATE_KEEP=0 RECIPE_FORCE_CPU=1 "$recipe" run "$here/rate.rs" --device cpu --cfg check64

# The kernels of the cards: build.rs writes their templates only where it finds the tools.
cards() {
	pacman -S --noconfirm --needed rocm-device-libs && mkdir -p /opt/rocm/lib/llvm/bin /opt/cuda && ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang || return 2
	fetch "$work/nvcc.tar.xz" https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz 7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681 || return 2
	tar -xJf "$work/nvcc.tar.xz" -C /opt/cuda --strip-components=1 || return 2
	CARGO_TARGET_DIR=$work/cards cargo build --release --lib || return 2
	local template
	template=$(ls -t "$work"/cards/release/build/recipe-*/out/recipe-amd-f32.ll | head -1) && ls "$(dirname "$template")" && bash "$here/kernel-ir.sh" "$(dirname "$template")" recipe.rs Cargo.toml
}
step cards cards
cat "$out/result.tsv"
exit 0
