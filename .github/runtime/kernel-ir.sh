#!/bin/bash
# Run branch of issue #1092, never merged: the Delta walk of murky and of this branch on one model and one runner.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$PWD
base=6f58ee03
work=$(mktemp -d)
mkdir -p "$work/murky"
tar -cf - --exclude=./target --exclude=./data . | tar -xf - -C "$work/murky"
mkdir -p "$work/murky/data"
curl -fsSL -o "$work/murky/amd-nv-cpu.ll" "https://raw.githubusercontent.com/nm-z/recipe-dev/$base/amd-nv-cpu.ll" || exit 2
diff -q amd-nv-cpu.ll "$work/murky/amd-nv-cpu.ll"
(cd "$work/murky" && cargo build --release --lib --bin recipe 2>&1 | tail -n 2) || exit 2
model=$work/model.gguf
curl -fsSL --retry 5 -o "$model" https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/main/Qwen3.5-0.8B-Q8_0.gguf || exit 2
echo "0ad885ffd4bb022fc4f0d33a3308fa108ef8613159d3b3a67e23abca056b7a6c  $model" | sha256sum -c || exit 2
head -c 2400 README.md > "$work/long"
printf 'The capital of France is' > "$work/short"
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1)"
one() { # NAME TREE PROMPT STEPS
	RECIPE_CORPUS_GGUF=$model RECIPE_CORPUS_STEPS=$4 RECIPE_CORPUS_NODES=$work/$1.nodes RECIPE_REFERENCE_WRITE=$work/$1.record \
		RNJ_PROMPT_FILE=$work/$3 RNJ_RAW_PROMPT=1 RECIPE_FORCE_CPU=1 \
		"$2/target/release/recipe" run "$here/corpus.rs" --device cpu --ctx 1536 > "$work/$1.log" 2>&1 || { echo "$1 failed"; tail -n 20 "$work/$1.log"; exit 1; }
	printf '%s\t%s\t%s\n' "$1" "$(sed -n 's/^speed\t//p' "$work/$1.log")" "$(sha256sum "$work/$1.record" | cut -c1-16)"
	awk -F'\t' -v name="$1" 'NR > 1 { op = tolower($4 " " $5); total += $9; if (op ~ /delta/) { delta += $9; forwards += $10; nodes++ } } END { printf "%s\tdelta %.6f s in %d nodes, %d forwards\tall nodes %.6f s\n", name, delta, nodes, forwards, total }' "$work/$1.nodes"
}
for round in 1 2; do
	one "long-murky-$round" "$work/murky" long 1
	one "long-walk-$round" "$root" long 1
	one "short-walk-$round" "$root" short 192
	one "short-murky-$round" "$work/murky" short 192
done
head -n 1 "$work/long-walk-1.nodes"
awk -F'\t' 'tolower($4 " " $5) ~ /delta/' "$work/long-walk-1.nodes" | head -n 2
cmp "$work/long-murky-1.record" "$work/long-walk-1.record" && echo "long: the logits are equal bit for bit"
cmp "$work/short-murky-1.record" "$work/short-walk-1.record" && echo "short: the logits are equal bit for bit"
CORPUS_STEPS=64 RECIPE_BIN=$root/target/release/recipe bash "$here/corpus.sh" qwen3.5-0.8b-q8 2>&1 | tail -n 4
