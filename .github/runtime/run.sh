#!/bin/bash
# Issue #1122: the parts of real models, derived for eight measured dies, and the
# decode of one over two processor dies held against one. Never merged.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/evidence
bin=$PWD/target/release/recipe
work=$(mktemp -d)
costs=$here/data/die-costs.tsv
export RECIPE_FORCE_CPU=1
# The programs go out with the evidence, for the machine that holds the whole model.
for script in dies flash; do rustc --edition=2024 "$here/$script.rs" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$out/$script" || echo "$script was not built"; done
cd "$work" || exit 2
awk -F'\t' '$1 == "rate" || ($1 == "die" && $2 == "nv0")' "$costs" > one.tsv
awk -F'\t' '$1 == "rate" || ($1 == "die" && $2 < "nv4") || ($1 == "link" && $2 < "nv4" && $3 < "nv4")' "$costs" > four.tsv
qwen() {
	file=Qwen3-0.6B-Q8_0.gguf
	curl -fsSL --retry 5 -o $file https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/$file
	echo "e150ed544dfe6016930c026a93913a5e3184181ebfe6ab2223ae01dd0491784c  $file" | sha256sum -c - || return 1
	"$bin" run "$here/dies.rs" --device cpu -- derive one.tsv qwen-one
	"$bin" run "$here/dies.rs" --device cpu -- derive four.tsv qwen-four
	"$bin" run "$here/dies.rs" --device cpu -- derive "$costs" qwen-eight
	"$bin" run "$here/dies.rs" --device cpu -- decode one.bin
	RECIPE_DIE_COSTS=$here/data/processor-costs.tsv "$bin" run "$here/dies.rs" --device cpu.cpu -- decode given one.bin
	RECIPE_DIE_COSTS= RECIPE_TRACE=1 RECIPE_TRACE_PATH=$work/measured.trace "$bin" run "$here/dies.rs" --device cpu.cpu -- decode measured one.bin
	grep -a '^derived dies=' measured.trace; grep -a '^die window ' measured.trace | tail -20
	echo "kept costs:"; cat ~/.cache/recipe/die-costs
}
flash() {
	xl=https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF/resolve/766911a6b7369840a91dbcd95f9f997acaab6cd6/UD-Q2_K_XL/Qwen3.8-Flash-Next-UD-Q2_K_XL
	rustc -O --edition=2024 -o cut "$here/cut.rs" || return 1
	for blocks in 4 16; do
		CUT_HOLES=1 ./cut $blocks flash$blocks.gguf $xl-0000{1,2,3}-of-00003.gguf || return 1
		for dies in one:one.tsv four:four.tsv eight:"$costs"; do
			timeout 420 "$bin" run "$here/flash.rs" --device cpu -- flash$blocks.gguf "${dies#*:}" flash$blocks-"${dies%%:*}" || echo "flash$blocks ${dies%%:*} ended with $?"
		done
	done
}
{ qwen; flash; } 2>&1 | tee "$out/dies.log"
cp ./*.tsv "$out"/
# The suite still runs when a part of this failed.
exit 0
