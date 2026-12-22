#!/bin/bash
# Run branch of issue #1044, never merged. It builds the two files of an installation, installs them in this container,
# uses the installed program, and hands the files out in evidence/install.
# They are built like those of the machine they are for: with rustup's Rust of RUST, because librecipe.rlib links with
# the rustc that built it and no other, and with the templates of both kinds of graphics cards.
set -euo pipefail
RUST=1.97.1
source=$PWD
out=$source/evidence/install
mkdir -p "$out" /opt/rocm/lib/llvm/bin /opt/cuda
pacman -S --noconfirm --needed rocm-device-libs > "$out/pacman.log" 2>&1
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
export CARGO_HOME=/tmp/cargo RUSTUP_HOME=/tmp/rustup CARGO_TARGET_DIR=/tmp/installed
curl -fsSL --retry 5 --retry-all-errors -o /tmp/rustup-init https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu/rustup-init
curl -fsSL --retry 5 --retry-all-errors https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu/rustup-init.sha256 | awk '{ print $1 "  /tmp/rustup-init" }' | sha256sum -c -
chmod +x /tmp/rustup-init
/tmp/rustup-init -y --no-modify-path --profile minimal --default-toolchain "$RUST" > "$out/rustup.log" 2>&1
export PATH=/tmp/cargo/bin:$PATH
rustc --version
cargo build --release --lib --bin recipe
install -m 755 /tmp/installed/release/recipe /usr/local/bin/recipe
install -m 644 /tmp/installed/release/librecipe.rlib /usr/local/bin/librecipe.rlib
cp /usr/local/bin/recipe /usr/local/bin/librecipe.rlib "$out/"
(cd "$out" && sha256sum recipe librecipe.rlib | tee SHA256SUMS)
rm -rf /tmp/installed
hash -r
echo "installed: $(command -v recipe)"

echo "== the suite with the installed program"
mkdir -p /tmp/suite
RECIPE_FORCE_CPU=1 RECIPE_SUITE_ROOT=$source/.github/runtime RECIPE_SUITE_WORK=/tmp/suite RECIPE_EVIDENCE=$out/suite.json \
	recipe "$source/.github/runtime/suite.rs" 2>&1 | tee "$out/suite.log" | grep -a '^check \|^SUITE\|^suite\|panicked'
grep -q 'SUITE PASS' "$out/suite.log"

echo "== the rnj-1 chat with the installed program"
curl -fsSL --retry 5 --retry-all-errors -o /tmp/rnj.gguf https://huggingface.co/lmstudio-community/rnj-1-instruct-GGUF/resolve/main/rnj-1-instruct-Q4_K_M.gguf
echo "20db36d08f35e2fd83a8214787c22e9a7e74765c6d3fee65698a5e60d870ad26  /tmp/rnj.gguf" | sha256sum -c -
cd /tmp
RECIPE_INPUT=/tmp/rnj.gguf recipe run "$source/rnj-1.rs" --device cpu --ctx 64 -p "Hello" 2>&1 | tee "$out/rnj-1.log" | grep -av '^node \|^gap ' | tail -n 20
printf 'What is the capital of France?\n/exit\n' | RECIPE_INPUT=/tmp/rnj.gguf timeout 900 recipe run "$source/rnj-1.rs" --device cpu --ctx 64 2>&1 | tee "$out/rnj-1-chat.log" | grep -av '^node \|^gap ' | tail -n 20
