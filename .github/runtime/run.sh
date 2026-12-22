#!/usr/bin/env bash
# Run branch, never merged: the cases of issues 1155 and 1067 with the installed program.
set -euo pipefail
here="$GITHUB_WORKSPACE/controller/.github/runtime"
old=391975c9ce494d09dfa464cd5ded6c4900c2dd2a
git clone -q --filter=blob:none --no-checkout https://github.com/nm-z/recipe-dev.git /tmp/old
(cd /tmp/old && git sparse-checkout set --no-cone '/*' '!/data/' && git checkout -q "$old" && cargo build --release --lib --bin recipe >/tmp/old.log 2>&1 || { tail -30 /tmp/old.log; exit 1; })
install -D -t /opt/recipe-old/bin /tmp/old/target/release/recipe /tmp/old/target/release/librecipe.rlib
install -D -t /usr/local/bin target/release/recipe target/release/librecipe.rlib
rm -rf /tmp/old
cd /tmp && command -v recipe
export RECIPE_FORCE_CPU=1
for program in /opt/recipe-old/bin/recipe /usr/local/bin/recipe; do
	work="$(mktemp -d)"
	echo "installed $program $(sha256sum "$program" | cut -c1-16)"
	"$program" run "$here/case-1155.rs" --device cpu -- "$work"
done 2>&1 | grep -E "^installed|^case|panicked|error" | tee "$GITHUB_WORKSPACE/candidate/evidence/case-1155.txt"
source "$here/interrupt.sh" 2>&1 | grep -E "^interrupt|panicked|error" | tee "$GITHUB_WORKSPACE/candidate/evidence/interrupt-1155.txt"
mkdir -p /tmp/suite
RECIPE_SUITE_ROOT="$here" RECIPE_SUITE_WORK=/tmp/suite RECIPE_EVIDENCE="$GITHUB_WORKSPACE/candidate/evidence/installed-suite.json" recipe "$here/suite.rs" 2>&1 | grep -E "^check .* FAIL|^suite |^SUITE PASS|panicked"
echo "run branch: the installed suite ended"
exit 1
