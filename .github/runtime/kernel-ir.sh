#!/bin/bash
# Run branch of issue 1091, never merged: the proof of the paths, then real models against llama.cpp and against murky.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
ours=$PWD/target/release/recipe
grep -m1 'model name' /proc/cpuinfo; nproc
timeout 600 bash "$here/proof/proof.sh" "$PWD"
echo "proof ended with $?"
base=$(mktemp -d)
git clone -q --depth 1 --branch murky https://github.com/nm-z/recipe-dev "$base/murky" && (cd "$base/murky" && git log -1 --format='murky %h %s' && cargo build -q --release --lib --bin recipe 2> /dev/null)
export CORPUS_WORK=$base/work CORPUS_STEPS=48
for config in llamacpp ""; do
	for round in 1 2; do
		for side in murky ours; do
			bin=$ours; [ $side = murky ] && bin=$base/murky/target/release/recipe
			echo "== $side round $round table ${config:-recipe}"
			RECIPE_BIN=$bin CORPUS_CONFIG=$config CORPUS_OUT=evidence/$side-${config:-recipe}-$round timeout 600 bash "$here/corpus.sh" qwen2.5-0.5b-q4 smollm2-135m-q8 2>&1 | grep -E '^(speed|recipe ended|[0-9]+	(residual|layer)	contraction|== [a-z0-9.-]+$)|	PASS	|	FAIL	|bound|error|panicked'
		done
	done
done
echo "== path times"
cut -c1-260 "$HOME"/.cache/recipe/paths/*.tsv
