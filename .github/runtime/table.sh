#!/bin/bash
# Run branch of issue #1047, never merged: the TurboQuant cache against the standard one over 4,096 positions of one model.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); source=$PWD; work=$(mktemp -d)
. "$here/variants.sh"
url=$1; sum=$2; widths="4 3.5 3"
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1), $(date)"
curl -fsSL --retry 5 --retry-all-errors -o "$work/model.gguf" "$url" & model=$!
variants "$widths"
wait "$model" && echo "$sum  $work/model.gguf" | sha256sum -c - || exit 2
export RECIPE_FORCE_CPU=1 COMPARE_TEXT=$here/compare.txt COMPARE_TOKENS=4097 COMPARE_IDS=$work/ids COMPARE_GGUF=$work/model.gguf
score() { SECONDS=0; env "$2" "$1" run "$here/compare.rs" --device cpu 2>&1; echo "ended with $? after $SECONDS s at $(date +%r)"; }
echo "== standard cache"
score "$source/target/release/recipe" RECIPE_REFERENCE_WRITE="$work/standard.bin"
for bits in $widths; do echo "== kv-turboquant at $bits bits"; score "${builds[$bits]}" RECIPE_REFERENCE="$work/standard.bin"; done
rm -f "$work/standard.bin"
echo "table.sh is done"
