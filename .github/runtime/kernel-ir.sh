#!/bin/bash
# Run branch of issue 1091, never merged: the proof of the paths, then real models against llama.cpp.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
grep -m1 'model name' /proc/cpuinfo; nproc
timeout 600 bash "$here/proof/proof.sh" "$PWD"
echo "proof ended with $?"
for config in "" llamacpp; do
	echo "== corpus with ${config:-the default table}"
	CORPUS_STEPS=48 CORPUS_CONFIG=$config CORPUS_OUT=evidence/corpus-${config:-default} timeout 900 bash "$here/corpus.sh" qwen2.5-0.5b-q4 2>&1 | tail -40
done
echo "== path times"
cat "$HOME"/.cache/recipe/paths/*.tsv
