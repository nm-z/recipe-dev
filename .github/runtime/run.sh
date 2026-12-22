#!/bin/bash
# Builds the folder for the card run of #1141: the program, its finished gfx1101 kernels and no compiler. Then it runs it here with every compiler gone.
set -uo pipefail
given=$(cd "$(dirname "$0")/../diagnose" && pwd); out=$PWD/evidence/card; here=/var/tmp/projection-1141; mkdir -p "$out" $here/cpu $here/amd $here/home /stub /cpu
fail() { echo "FAILED: $*" | tee -a "$out/result"; exit 1; }
pacman -S --noconfirm --needed zstd rocm-llvm rocm-device-libs > "$out/pacman.log" 2>&1 || fail pacman
pacman -Q clang llvm rocm-llvm rocm-device-libs glibc | tee "$out/versions"
ln -s /usr/bin/clang $here/cpu/clang; ln -s /opt/rocm/lib/llvm/bin/clang $here/amd/clang
sed -i -E "/^cpu-compiler = /s#linux = \"[^\"]*\"#linux = \"$here/cpu/clang\"#; /^hsa-compiler = /s#linux = \"[^\"]*\"#linux = \"$here/amd/clang\"#" Cargo.toml
grep -E '^(cpu|hsa)-compiler = ' Cargo.toml | tee -a "$out/versions"
CARGO_INCREMENTAL=0 CARGO_TERM_COLOR=never cargo build --release --lib --bin recipe > "$out/build.log" 2>&1 || { tail -30 "$out/build.log"; fail build; }
rustc --edition=2024 "$given/projection.rs" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -C strip=symbols -o $here/projection || fail projection
clang -O1 -shared -fPIC -o /stub/libhsa-runtime64.so.1 "$given/hsa.c" -ldl || fail stand-in
HOME=/cpu RECIPE_DEVICE=cpu REPEAT=20 $here/projection /cpu > "$out/cpu.log" 2>&1 || fail processor
grep '^run' "$out/cpu.log" | cut -d' ' -f3- | sort | uniq -c > $here/expected.lines; cat $here/expected.lines
card() { export LD_LIBRARY_PATH=/stub LD_PRELOAD=/stub/libhsa-runtime64.so.1 FAKE_WAVE=32 FAKE_CUS=54 FAKE_PROPERTIES=$given/card-$1; }
for lds in 64 128; do for trace in 0 1; do
	( card $lds; mkdir -p /work; HOME=$here/home RECIPE_DEVICE=amd0 RECIPE_TRACE=$trace RECIPE_TRACE_PATH=$out/compile-$lds-$trace REPEAT=1 $here/projection /work ) > "$out/compile-$lds-$trace.log" 2>&1 || fail "compile $lds $trace"
done; done
grep -h 'native artifact key' "$out"/compile-*-1 | cut -d' ' -f3- | tee "$out/keys"
$here/cpu/clang -target x86_64-unknown-linux-gnu -march=native '-###' -x ir -c /dev/null -o /dev/null 2> /tmp/answer; mv /tmp/answer $here/cpu/answer
rm $here/cpu/clang $here/amd/clang
printf '#!/bin/bash\n# Stands in the place of clang. It names a processor, as a runner recorded it, and compiles nothing.\nfor word in "$@"; do [ "$word" = "-###" ] && { cat "$(dirname "$0")/answer" >&2; exit 0; }; done\necho "refused: this folder starts no compiler" >&2; exit 1\n' > $here/cpu/clang
printf '#!/bin/bash\necho "refused: this folder starts no compiler" >&2; exit 1\n' > $here/amd/clang
cp "$given/run.sh" "$given/projection.rs" $here/; chmod +x $here/run.sh $here/cpu/clang $here/amd/clang
find $here/home \( -name 'schedule-*' -o -name '.recipe-native-*' -o -name cpu-peaks \) -delete
for object in $here/home/.cache/recipe/native/*/artifact.hsaco; do llvm-objdump -d --no-show-raw-insn "$object" | awk -v name="$(basename "$(dirname "$object")")" '/^[0-9a-f]+ <.*>:$/ { f = $2; gsub(/[<>:]/, "", f) } $1 == "s_barrier" { b++ } $1 ~ /^s_swappc/ && f == "recipe_model_block0" { c++ } END { print name, "calls in the block:", c, "barriers:", b }'; done | tee "$out/calls"
tar -C /var/tmp -cf - projection-1141 | zstd -q -19 -o "$out/projection-1141.tar.zst"; sha256sum "$out/projection-1141.tar.zst" | cut -d' ' -f1 | tee "$out/sha256"
# Here with no compiler left: the stand-in computes nothing, so every number is zero and run.sh has to say FAIL, but each program has to end with 0.
mkdir /gone && mv /usr/bin/clang* /opt/rocm/lib/llvm/bin/clang* /usr/bin/ld.lld /gone/
for lds in 64 128; do ( card $lds; mkdir -p /kfd/$lds/1; cp $given/card-$lds /kfd/$lds/1/properties; KFD=/kfd/$lds $here/run.sh ) > "$out/dry-$lds.log" 2>&1; echo "dry $lds ends with $?"; cat "$out/dry-$lds.log"; grep -c 'cache=hit' $here/traced.trace; grep -c 'cache=miss' $here/traced.trace; done | tee "$out/dry"
# And the comparison itself: the processor's own lines have to pass it.
(cd $here && worst=$(paste <(cut -c9- expected.lines | grep -oE -- '-?[0-9]+\.[0-9]+(e-?[0-9]+)?') <(cut -c9- expected.lines | grep -oE -- '-?[0-9]+\.[0-9]+(e-?[0-9]+)?') | awk 'NF != 2 { print "no match"; exit } END { print NR, "numbers" }'); echo "comparison sees $worst") | tee -a "$out/dry"
ls -la $here $here/home/.cache/recipe/native | tee "$out/folder"
exit 1 # nothing else has to run on this branch
