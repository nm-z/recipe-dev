#!/bin/bash
# Runs the path probe of Recipe on the NVIDIA card of this machine with kernels that were compiled elsewhere.
# The build names a compiler path that exists only there, so a kernel missing from the cache ends with an error.
cd "$(dirname "$0")" || exit 2
export HOME=$PWD/home RECIPE_DEVICE=nv0
mkdir -p "$HOME/.cache/recipe"
[ -d "$HOME/.cache/recipe/native" ] || tar -xzf native.tar.gz -C "$HOME/.cache/recipe"
while read -r kind bits table; do RECIPE_CONFIG=$table timeout 60 nice -n 19 ./nvpaths run "$kind" "$bits" "$PWD" 2>&1 | tail -3; done < cases.txt
cat "$HOME"/.cache/recipe/paths/*.tsv
