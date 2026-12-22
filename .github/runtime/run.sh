#!/bin/bash
# Run branch of issue 671, never merged: the per-layer embedding of a real checkpoint, Recipe against llama.cpp.
# The checkpoint is Qwen3.8-Flash-Next-UD-IQ1_S at its public revision of August 28, 2026. Its files keep their sizes
# and offsets; only the byte ranges that the run reads are filled, and the rest are holes.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
recipe=$PWD/target/release/recipe
work=$PWD/work-ple
mkdir -p "$work/parts" "$work/ref" "$work/llama"
pacman -S --noconfirm --needed luajit > /dev/null
cd "$work"
name=Qwen3.8-Flash-Next-UD-IQ1_S
source=https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF/resolve/be60321be4a38386344b529db0153382a2d31a5b/UD-IQ1_S/$name
tag=b13595
gawk -f "$here/ranges.awk" "$here/ple-rows-whole.txt" "$here/ple-rows-ended.txt" "$here/ple-rows-next.txt" "$here/ple-rows-card.txt" > ranges.txt
cdn() { curl -fsSI --retry 5 "$1" | tr -d '\r' | sed -n 's/^location: //Ip' | head -1; }
second=$(cdn "$source-00002-of-00003.gguf")
third=$(cdn "$source-00003-of-00003.gguf")
{
	printf 'url = "%s"\noutput = "%s"\nlocation\nfail\nsilent\nshow-error\nretry = 5\n' "$source-00001-of-00003.gguf" "$name-00001-of-00003.gguf"
	printf 'next\nurl = "%s"\noutput = "parts/third"\nrange = "0-40223"\nfail\nsilent\nshow-error\nretry = 5\n' "$third"
	printf 'next\nurl = "%s"\noutput = "llama.tar.gz"\nlocation\nfail\nsilent\nshow-error\nretry = 5\n' "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz"
	while read -r part start length; do
		printf 'next\nurl = "%s"\noutput = "parts/%s"\nrange = "%s-%s"\nfail\nsilent\nshow-error\nretry = 5\n' "$second" "$part" "$start" "$((start + length - 1))"
	done < ranges.txt
} > fetch.cfg
SECONDS=0
curl --parallel --parallel-max 16 --config fetch.cfg
echo "fetched $(du -sh parts | cut -f1) in $SECONDS s"
echo "88a1420825a9304063e882ada29d438263617f51ac8923d438d927496693bafd  $name-00001-of-00003.gguf" | sha256sum -c -
echo "a7a16bb3e3af3a8a4e88c279bc6b7edcb3de1b3d1246dc021cc6a6b147eb03fc  llama.tar.gz" | sha256sum -c -
sha256sum -c "$here/parts.sha256"
rows=$(gawk '/^row-/ { print "parts/" $1 }' ranges.txt | xargs cat | sha256sum | cut -d' ' -f1)
[ "$rows" = b1e809685f8d54dfbb9e10f517ee8069c35fbb4321bbad25e78e13271c13424b ] || { echo "the table rows differ: $rows"; exit 1; }
truncate -s 49990818368 "$name-00002-of-00003.gguf"
truncate -s 22544696352 "$name-00003-of-00003.gguf"
dd if=parts/third of="$name-00003-of-00003.gguf" conv=notrunc status=none
while read -r part start length; do
	dd if="parts/$part" of="$name-00002-of-00003.gguf" bs=4M oflag=seek_bytes seek="$start" conv=notrunc status=none
done < ranges.txt
rm -r parts
tar -xzf llama.tar.gz -C llama
libraries=$work/llama/llama-$tag
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1)"
SECONDS=0
LD_LIBRARY_PATH=$libraries luajit "$here/ple-reference.lua" "$libraries" "$work/$name-00001-of-00003.gguf" "$work/ref" "$(nproc)" 2> reference.err || { tail -20 reference.err; exit 1; }
echo "llama.cpp $tag ended after $SECONDS s"
cmp ref/whole.rows.txt "$here/ple-rows-whole.txt"
cmp ref/ended.rows.txt "$here/ple-rows-ended.txt"
failed=0
for profile in recipe llamacpp; do
	SECONDS=0
	echo "== profile $profile"
	RECIPE_FORCE_CPU=1 timeout 900 env PLE_MODEL=$work/$name-00001-of-00003.gguf PLE_REFERENCE=$work/ref "$recipe" run "$here/ple-probe.rs" --device cpu --ctx 16 --cfg "$profile" 2>&1 | gawk '!/^unread: /' || failed=1
	echo "profile $profile ended after $SECONDS s"
done
echo "== two dies on the processor"
SECONDS=0
RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..1 RECIPE_TRACE_PATH=$work/split.txt RECIPE_FORCE_CPU=1 PLE_ONLY=1 timeout 600 env PLE_MODEL=$work/$name-00001-of-00003.gguf PLE_REFERENCE=$work/ref "$recipe" run "$here/ple-probe.rs" --device cpu.cpu --ctx 16 2>&1 | gawk '!/^unread: /' | cut -c1-300 || failed=1
grep -h 'split region\|split output' split.txt | cut -c1-200 | sort -u || true
echo "two dies ended after $SECONDS s"
# The part for a card with less than 1 GB: its values on the processor, and the same program with the NVIDIA
# templates. Its compiler is /usr/bin/false, so on the machine of the card it only leaves the kernel it needs.
echo "== card part on the processor"
mkdir -p ../evidence/card/cpu
RECIPE_FORCE_CPU=1 timeout 600 env PLE_MODEL=$work/$name-00001-of-00003.gguf PLE_OUT=$work/../evidence/card/cpu "$recipe" run "$here/ple-card.rs" --device cpu --ctx 16 2>&1 | gawk '!/^unread: /' | cut -c1-300 || failed=1
cd ..
rm -r "$work"
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
mkdir -p /opt/cuda /tmp/card
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
cp -r .cargo Cargo.toml Cargo.lock build.rs recipe.rs cli.rs amd-nv-cpu.ll barrier.ptx README.md /tmp/card/
sed -i 's|^nvidia-compiler = .*|nvidia-compiler = { linux = "/usr/bin/false", windows = "/usr/bin/false" }|' /tmp/card/Cargo.toml
echo "== the library with the NVIDIA backend alone"
(cd /tmp/card && CARGO_TARGET_DIR=/tmp/alone cargo check --lib 2>&1 | grep -A12 '^error' || echo "it compiles")
pacman -S --noconfirm --needed rocm-device-libs > /dev/null
mkdir -p /opt/rocm/lib/llvm/bin
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
(cd /tmp/card && CARGO_TARGET_DIR=/tmp/gpu cargo build --release --lib --bin recipe 2>&1 | grep -A12 '^error' || true)
rustc --edition=2024 "$here/ple-card.rs" --extern recipe=/tmp/gpu/release/librecipe.rlib -L dependency=/tmp/gpu/release/deps -o evidence/card/ple-card || echo "the card program did not build"
ls -la evidence/card evidence/card/cpu
echo "comparison $([ $failed = 0 ] && echo passed || echo failed)"
exit 0
