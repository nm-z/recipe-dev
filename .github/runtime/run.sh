#!/bin/bash
# Run branch of issue #1044, never merged: the corpus branch with the sliding window of #1087, on the three files whose
# architecture is gemma3, and rnj-1.rs with and without its .yarn line, which have to give the same logits.
set -uo pipefail
CORPUS_FP32=1 CORPUS_STEPS=256 bash "$(dirname "$0")/corpus.sh" gemma-3-1b-q8 gemma-3-1b-q4 rnj-1-q4
status=$?
work=$PWD/evidence/yarn
mkdir -p "$work"
file=$(find / -xdev -name 'rnj-1*Q4_K_M.gguf' -size +1G 2> /dev/null | head -n 1)
if [ -z "$file" ]; then
	file=/tmp/rnj.gguf
	curl -fsSL --retry 5 --retry-all-errors -o $file https://huggingface.co/lmstudio-community/rnj-1-instruct-GGUF/resolve/main/rnj-1-instruct-Q4_K_M.gguf || exit 1
fi
awk '/^\t+\.yarn\($/ { skip = 1 } !skip { print } skip && /^\t+\),$/ { skip = 0; print "\t\t\t\t\t," }' rnj-1.rs > "$work/without.rs"
cp rnj-1.rs "$work/with.rs"
diff "$work/with.rs" "$work/without.rs"
rlib=$(find target/release -maxdepth 1 -name librecipe.rlib | head -n 1)
for name in with without; do
	rustc --edition=2024 "$work/$name.rs" --extern recipe="$rlib" -L dependency=target/release/deps -o "/tmp/$name" 2> "$work/$name.rustc" || { cat "$work/$name.rustc"; exit 1; }
	RECIPE_INPUT=$file RECIPE_DEVICE=cpu RECIPE_CONTEXT=64 RECIPE_MESSAGE="The capital of France is Paris, and the river that runs through it is the Seine. Its mouth lies near Le Havre, on the coast of the English Channel." RECIPE_SCORE=1 timeout 900 "/tmp/$name" > "$work/$name.log" 2>&1
	echo "$name ended with $?"
	grep '^t' "$work/$name.log" | tail -n 4
done
if cmp <(grep '^t' "$work/with.log") <(grep '^t' "$work/without.log") && grep -q '^total ' "$work/with.log"; then echo "yarn PASS"; else echo "yarn FAIL"; status=1; fi
exit $status
