#!/bin/bash
# Builds one NVIDIA program of the commit before the fusion and one of this commit.
# They run on a machine with a card and no compiler. The compiler path in them names a stand-in there, which keeps the module of the
# model and puts in the object that GitHub compiled from it. evidence/gpu/VERSION/qwen25 are the programs.
set -euo pipefail
base=9d571b6a460da3402ba82bfe710e509c50788fa2
change=$PWD given=$(cd "$(dirname "$0")" && pwd) out=$PWD/evidence/gpu
stand=/tmp/recipe-982
mkdir -p "$out" /opt/cuda "$stand" /card
ln -s /usr/bin/clang "$stand/clang"
curl -fsSL --retry 5 https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz -o /card/nvcc.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /card/nvcc.tar.xz" | sha256sum -c -
tar -xJf /card/nvcc.tar.xz -C /opt/cuda --strip-components=1
git init -q /card/base
(cd /card/base && git sparse-checkout set --no-cone '/*' '!/data/' && git fetch -q --depth 1 --filter=blob:none https://github.com/nm-z/recipe-dev.git "$base" && git checkout -q FETCH_HEAD)
mkdir /card/change && tar -c --exclude=./target --exclude=./evidence --exclude=./.git . | tar -x -C /card/change
program() {
	cd "/card/$1" && mkdir -p "$out/$1"
	sed -i -e "/^nvidia-compiler = /s|/usr/bin/clang|$stand/clang|" -e "/^nvidia-codegen = /s|/usr/bin/llc|$stand/llc|" Cargo.toml
	cargo build --release --lib --bin recipe
	cat "$given/qwen25.head.rs" "$given/drive.rs" > "/card/$1.rs"
	rustc --edition=2024 --crate-name qwen25 -A warnings "/card/$1.rs" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$out/$1/qwen25"
	grep -c "$stand/clang" "$out/$1/qwen25" && grep -c 'libcuda.so.1' "$out/$1/qwen25"
}
program base > "$out/base.log" 2>&1 & first=$!
program change > "$out/change.log" 2>&1 || { tail -40 "$out/change.log"; exit 1; }
wait $first || { tail -40 "$out/base.log"; exit 1; }
tail -n 2 "$out/base.log" && tail -n 2 "$out/change.log"
ls -la "$out"/*
