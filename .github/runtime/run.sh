#!/usr/bin/env bash
# nm-z/recipe-dev#1110: the suite against a decoder that takes 2c+1 as the value of grid level c,
# as before 3ac9fbe. Four of the nine decode checks have to fail. The unchanged source follows in the suite step.
set -euo pipefail
here="$PWD"
old="$here-old-levels"
cp -a "$here" "$old"
cd "$old"
sed -i 's/^const IQ2_LEVELS: .*/const IQ2_LEVELS: [u16; 3] = [1, 3, 5];/; s/^const IQ3_XXS_LEVELS: .*/const IQ3_XXS_LEVELS: [u16; 8] = [1, 3, 5, 7, 9, 11, 13, 15];/' recipe.rs
grep -n '_LEVELS: ' recipe.rs | tee "$here/evidence/old-levels.txt"
cargo build --release --lib --bin recipe
mkdir -p evidence work
RECIPE_FORCE_CPU=1 \
RECIPE_SUITE_ROOT="$GITHUB_WORKSPACE/controller/.github/runtime" \
RECIPE_SUITE_WORK="$old/work" \
RECIPE_EVIDENCE="$old/evidence/suite.json" \
	./target/release/recipe "$GITHUB_WORKSPACE/controller/.github/runtime/suite.rs" > "$here/evidence/old-levels.log" 2>&1 || echo "the suite ended with $?"
echo "with the levels of before 3ac9fbe:"
grep '^check ' "$here/evidence/old-levels.log" | grep -E ' FAIL |^check decode_' || tail -40 "$here/evidence/old-levels.log"
