#!/usr/bin/env bash
# Run branch, never merged: is the bf16 plateau of the normalization model Recipe's or the format's?
set -euo pipefail
here="$GITHUB_WORKSPACE/controller/.github/runtime"
pacman -S --noconfirm --needed lua >/dev/null
RECIPE_FORCE_CPU=1 ./target/release/recipe run "$here/plateau.rs" --device cpu -- "$PWD/evidence/sequence.csv" | tee evidence/plateau.txt
for formats in "fp64 fp64" "fp32 fp32" "fp16 fp16" "bf16 bf16" "bf16 fp32" "fp32 bf16"; do for seed in 17 1 2 3 4 5 6 7; do echo "$formats $seed"; done; done \
	| xargs -P 4 -L 1 lua "$here/plateau.lua" | sort | tee -a evidence/plateau.txt
echo "run branch: the suite runs on the change branch"
exit 1
