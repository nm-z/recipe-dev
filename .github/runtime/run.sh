#!/bin/bash
# Run branch of issue #1044, never merged. It builds the folder for one rnj-1 prompt on a gfx1101 card, in the way of
# recdev-1141 for #1141: the program, its finished kernels and no compiler. Then it runs it here with every compiler gone.
set -uo pipefail
given=$PWD/.github/diagnose
out=$PWD/evidence/card
here=/var/tmp/rnj-1-card
mkdir -p "$out" $here/cpu $here/amd $here/home /stub
fail() { echo "FAILED: $*" | tee -a "$out/result"; exit 1; }
pacman -S --noconfirm --needed zstd rocm-llvm rocm-device-libs > "$out/pacman.log" 2>&1 || fail pacman
pacman -Q clang rocm-llvm rocm-device-libs glibc | tee "$out/versions"
ln -s /usr/bin/clang $here/cpu/clang
ln -s /opt/rocm/lib/llvm/bin/clang $here/amd/clang
sed -i -E "/^cpu-compiler = /s#linux = \"[^\"]*\"#linux = \"$here/cpu/clang\"#; /^hsa-compiler = /s#linux = \"[^\"]*\"#linux = \"$here/amd/clang\"#" Cargo.toml
grep -E '^(cpu|hsa)-compiler = ' Cargo.toml | tee -a "$out/versions"
CARGO_INCREMENTAL=0 CARGO_TARGET_DIR=/tmp/card cargo build --release --lib --bin recipe > "$out/build.log" 2>&1 || { tail -30 "$out/build.log"; fail build; }
rustc --edition=2024 rnj-1.rs --extern recipe=/tmp/card/release/librecipe.rlib -L dependency=/tmp/card/release/deps -C strip=symbols -o $here/rnj-1 || fail program
clang -O1 -shared -fPIC -o /stub/libhsa-runtime64.so.1 "$given/hsa.c" -ldl || fail stand-in
curl -fsSL --retry 5 --retry-all-errors -o /tmp/rnj.gguf https://huggingface.co/lmstudio-community/rnj-1-instruct-GGUF/resolve/main/rnj-1-instruct-Q4_K_M.gguf || fail model
echo "20db36d08f35e2fd83a8214787c22e9a7e74765c6d3fee65698a5e60d870ad26  /tmp/rnj.gguf" | sha256sum -c - || fail model
stat -c %s /tmp/rnj.gguf | tee $here/model.bytes
card() { export LD_LIBRARY_PATH=/stub LD_PRELOAD=/stub/libhsa-runtime64.so.1 FAKE_WAVE=32 FAKE_CUS=54 FAKE_PROPERTIES=$given/card-64; }
( card; HOME=$here/home RECIPE_INPUT=/tmp/rnj.gguf RECIPE_DEVICE=amd0 RECIPE_CONTEXT=4096 RECIPE_MESSAGE=Hi RECIPE_TRACE=0 timeout 900 $here/rnj-1 ) > "$out/compile.log" 2>&1 || { tail -4 "$out/compile.log" | cut -c1-300; fail compile; }
$here/cpu/clang -target x86_64-unknown-linux-gnu -march=native '-###' -x ir -c /dev/null -o /dev/null 2> $here/cpu/answer
rm $here/cpu/clang $here/amd/clang
printf '#!/bin/bash\n# Stands in the place of clang. It names a processor, as a runner recorded it, and compiles nothing.\nfor word in "$@"; do [ "$word" = "-###" ] && { cat "$(dirname "$0")/answer" >&2; exit 0; }; done\necho "refused: this folder starts no compiler" >&2; exit 1\n' > $here/cpu/clang
printf '#!/bin/bash\necho "refused: this folder starts no compiler" >&2; exit 1\n' > $here/amd/clang
cp "$given/run.sh" $here/
chmod +x $here/run.sh $here/cpu/clang $here/amd/clang
find $here/home \( -name 'schedule-*' -o -name '.recipe-native-*' -o -name cpu-peaks \) -delete
find $here/home -name 'artifact.*' -printf '%P %s\n' | tee "$out/kernels"
tar -C /var/tmp -cf - rnj-1-card | zstd -q -10 -o "$out/rnj-1-card.tar.zst"
(cd "$out" && sha256sum rnj-1-card.tar.zst | tee SHA256SUMS)
# Here with no compiler left. The stand-in computes nothing, so run.sh has to say FAIL, but the program has to end with 0.
mkdir /gone && mv /usr/bin/clang* /opt/rocm/lib/llvm/bin/clang* /usr/bin/ld.lld /gone/
mkdir -p /kfd/1 /drm/card1/device
cp "$given/card-64" /kfd/1/properties
echo 12868124672 > /drm/card1/device/mem_info_vram_total
echo 9000000000 > /drm/card1/device/mem_info_vram_used
( card; DRY=1 KFD=/kfd DRM=/drm $here/run.sh /tmp/rnj.gguf ); echo "with 3.6 GB of card memory free it ends with $?, 2 is right"
echo 3256352768 > /drm/card1/device/mem_info_vram_used
( card; DRY=1 LIMIT=600 KFD=/kfd DRM=/drm $here/run.sh /tmp/rnj.gguf ) > "$out/dry.log" 2>&1
echo "the dry run ends with $?, 1 is right"
tail -n 2 "$out/dry.log" | cut -c1-200
grep -q '^FAIL exit=0$' "$out/dry.log" || fail "the dry run"
