#!/bin/bash
# Run branch of issue 1120, never merged: a mixture of experts on one part of the processor and on two,
# with the change of this branch and with murky at e872fcc0, which does not have it.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$PWD/work-1120 evidence=$PWD/evidence/1120
mkdir -p "$work" "$evidence"
base=e872fcc0
git init -q "$work/murky" && cd "$work/murky" && git fetch -q --depth 40 --filter=blob:none https://github.com/nm-z/recipe-dev.git murky && git checkout -q "$base" -- . ':!data' 2>/dev/null || git checkout -q "$base"
(cargo build --release --lib --bin recipe > "$evidence/murky-build.log" 2>&1; echo "murky $(git rev-parse --short "$base") build exit=$?")
cd - > /dev/null
rustc --edition=2024 "$here/splitmoe.rs" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$work/splitmoe-change" 2>&1 | grep -A12 "^error" 
rustc --edition=2024 "$here/splitmoe.rs" --extern recipe="$work/murky/target/release/librecipe.rlib" -L dependency="$work/murky/target/release/deps" -o "$work/splitmoe-murky" 2>&1 | grep -A12 "^error"
one() {
	local program=$1 kind=$2 shared=$3 device=$4
	local out=$work/$program-$kind-$shared-$device
	RECIPE_FORCE_CPU=1 RECIPE_DEVICE=$device RECIPE_TRACE=1 RECIPE_TRACE_PATH=$out.trace timeout 120 "$work/splitmoe-$program" "$kind" "$shared" "$out" 2>&1 | tail -3
	grep -a "^.*split region\|split output" "$out.trace" | sort -u | sed 's/^/  /' | cut -c1-200
}
for case in "murky q8_0 none" "murky q8_0 ungated" "change q8_0 none" "change q8_0 ungated" "change q2_0 none" "change q2_0 ungated"; do
	read -r program kind shared <<< "$case"
	echo "== $case"
	one "$program" "$kind" "$shared" cpu
	one "$program" "$kind" "$shared" cpu.cpu
	"$work/splitmoe-change" cmp "$work/$program-$kind-$shared-cpu" "$work/$program-$kind-$shared-cpu.cpu"
done
echo "== the same weights in both formats, one part"
"$work/splitmoe-change" cmp "$work/change-q8_0-ungated-cpu" "$work/change-q2_0-ungated-cpu"
cp "$work"/*.trace "$evidence/" 2>/dev/null
exit 0
