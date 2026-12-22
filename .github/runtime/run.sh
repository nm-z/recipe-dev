#!/bin/bash
# Run branch of issue 671, never merged: the per-layer embedding of Qwen3.8-Flash-Next UD-IQ1_S for a card with less
# than 1 GB. It hands out the values on the processor and the same program with the NVIDIA templates. The compiler of
# that program is /usr/bin/false, so on the machine of the card it only leaves the kernel it needs, as failed.ll. A
# module kernels/NAME.sm_VERSION.ll.gz comes back as the cubin that the program loads.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/evidence/card
mkdir -p "$out/cpu" /opt/cuda /tmp/card /tmp/model/parts
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
shopt -s nullglob
for packed in "$here"/kernels/*.ll.gz; do gunzip -k "$packed"; done
for module in "$here"/kernels/*.ll; do
	name=$(basename "$module" .ll)
	target=${name##*.}
	clang -target nvptx64-nvidia-cuda -march="$target" --cuda-feature=+ptx71 -O2 -emit-llvm -c -x ir "$module" -Xclang -mlink-builtin-bitcode -Xclang /opt/cuda/nvvm/libdevice/libdevice.10.bc -o "/tmp/$name.bc"
	llc -mtriple=nvptx64-nvidia-cuda -mcpu="$target" -mattr=+ptx71 -O2 -o "$out/$name.ptx" "/tmp/$name.bc"
	/opt/cuda/bin/ptxas -arch="$target" -O3 -c -o "/tmp/$name.o.cubin" "$out/$name.ptx"
	/opt/cuda/bin/nvlink -arch="$target" "/tmp/$name.o.cubin" -o "$out/$name.cubin"
	echo "compiled $name"
done
files=("$here"/kernels/*.ll)
[ ${#files[@]} = 0 ] || { ls -la "$out"; exit 0; }

cd /tmp/model
name=Qwen3.8-Flash-Next-UD-IQ1_S
source=https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF/resolve/be60321be4a38386344b529db0153382a2d31a5b/UD-IQ1_S/$name
{
	echo "header 0 37696"; echo "mixer 357618496 7004160"; echo "embed 29164760896 386416640"; echo "hc 30359963456 7168000"; echo "ssm 30374299456 14050176"; echo "ple 31345164992 35102720"
	tr ' ' '\n' < "$here/ple-rows-card.txt" | gawk '!seen[$1]++ { print "row-" $1, 364622656 + $1 * 90, 90 }'
} > ranges.txt
cdn() { curl -fsSI --retry 5 "$1" | tr -d '\r' | sed -n 's/^location: //Ip' | head -1; }
second=$(cdn "$source-00002-of-00003.gguf")
third=$(cdn "$source-00003-of-00003.gguf")
{
	printf 'url = "%s"\noutput = "%s"\nlocation\nfail\nsilent\nshow-error\nretry = 5\n' "$source-00001-of-00003.gguf" "$name-00001-of-00003.gguf"
	printf 'next\nurl = "%s"\noutput = "parts/third"\nrange = "0-40223"\nfail\nsilent\nshow-error\nretry = 5\n' "$third"
	while read -r part start length; do printf 'next\nurl = "%s"\noutput = "parts/%s"\nrange = "%s-%s"\nfail\nsilent\nshow-error\nretry = 5\n' "$second" "$part" "$start" "$((start + length - 1))"; done < ranges.txt
} > fetch.cfg
curl --parallel --parallel-max 16 --config fetch.cfg
truncate -s 49990818368 "$name-00002-of-00003.gguf"
truncate -s 22544696352 "$name-00003-of-00003.gguf"
dd if=parts/third of="$name-00003-of-00003.gguf" conv=notrunc status=none
while read -r part start length; do dd if="parts/$part" of="$name-00002-of-00003.gguf" bs=4M oflag=seek_bytes seek="$start" conv=notrunc status=none; done < ranges.txt
rm -r parts
cd - > /dev/null
RECIPE_FORCE_CPU=1 timeout 600 env PLE_MODEL=/tmp/model/$name-00001-of-00003.gguf PLE_OUT="$out/cpu" ./target/release/recipe run "$here/ple-card.rs" --device cpu --ctx 16 2>&1 | gawk '!/^unread: /' | cut -c1-300
cp -r .cargo Cargo.toml Cargo.lock ./*.rs amd-nv-cpu.ll barrier.ptx README.md /tmp/card/
sed -i 's|^nvidia-compiler = .*|nvidia-compiler = { linux = "/usr/bin/false", windows = "/usr/bin/false" }|' /tmp/card/Cargo.toml
(cd /tmp/card && CARGO_TARGET_DIR=/tmp/gpu cargo build --release --lib --bin recipe 2>&1 | grep -A12 -E '^error|Finished' || true)
rustc --edition=2024 "$here/ple-card.rs" --extern recipe=/tmp/gpu/release/librecipe.rlib -L dependency=/tmp/gpu/release/deps -o "$out/ple-card"
ls -la "$out" "$out/cpu"
