#!/bin/bash
# Builds everything run.sh needs into the folder $1, from the source tree in the current folder.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
mkdir -p "$out" /opt/recipe-build /opt/cuda /tmp/stand-in /tmp/fill
ln -sf /usr/bin/clang /opt/recipe-build/clang
ln -sf /usr/bin/llc /opt/recipe-build/llc
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c --quiet -
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
source=$(mktemp -d)
cp -r Cargo.toml Cargo.lock build.rs recipe.rs cli.rs reference.rs amd-nv-cpu.ll barrier.ptx "$source/"
cp -r .cargo "$source/" 2> /dev/null || true
suite=$here/../suite.rs
cd "$source"
sed -i -e '/^cpu-compiler = /s|linux = "/usr/bin/clang"|linux = "/opt/recipe-build/clang"|' -e '/^nvidia-compiler = /s|linux = "/usr/bin/clang"|linux = "/opt/recipe-build/clang"|' -e '/^nvidia-codegen = /s|linux = "/usr/bin/llc"|linux = "/opt/recipe-build/llc"|' Cargo.toml
# RECIPE_FILL_PATH=NAME compiles every candidate and the model with that path, runs nothing, and ends. The module text is untouched.
sed -i -e 's|^			let mut reference = (String::new(), Vec::new());$|			if let Ok(name) = std::env::var("RECIPE_FILL_PATH") {\n				let mut chosen = graph.clone();\n				for sum in \&sums { chosen.nodes[sum.index].path = Some(sum.paths.iter().copied().find(\|path\| PACKED_PATHS[*path].name == name).expect("a path of this sum")); }\n				return Ok(Some(chosen));\n			}\n&|' -e 's|^		Ok((artifact, schedule, shapes, register_values, waves, element, shared_values))$|		if measured.is_some() \&\& std::env::var_os("RECIPE_FILL_PATH").is_some() { std::process::exit(0); }\n&|' -e 's|^			found.push(shared_cpu_device()?);$|			found.extend(shared_cpu_device());|' recipe.rs
[ "$(grep -c 'RECIPE_FILL_PATH\|found.extend(shared_cpu_device())' recipe.rs)" = 3 ]
CARGO_TARGET_DIR=/tmp/fill/target cargo build --release --lib 2>&1 | tail -2
{
	echo 'use recipe::*; use std::path::{Path, PathBuf};'
	echo 'const PACKED_WIDTH: usize = 2048; const PACKED_HIDDEN: usize = 2048; const PACKED_TOKENS: usize = 16;'
	for name in gguf_text packed_blocks write_packed_checkpoint; do awk -v start="^fn $name\\\\(" '$0 ~ start {p = 1} p {print} p && /^}$/ {exit}' "$suite"; done
	cat "$here/main.txt"
} > nvpaths.rs
rustc --edition=2024 -A warnings nvpaths.rs --extern recipe=/tmp/fill/target/release/librecipe.rlib -L dependency=/tmp/fill/target/release/deps -o "$out/nvpaths"
clang -shared -fPIC -O1 -Wl,-soname,libcuda.so.1 -o /tmp/stand-in/libcuda.so.1 "$here/cuda.c"
printf '%s\n' "12 8 recipe" "13 8 recipe" "14 8 recipe" "8 8 recipe" "12 8 llamacpp" "14 8 llamacpp" "12 32 recipe" "13 32 recipe" "14 32 recipe" "8 32 recipe" > "$out/cases.txt"
export HOME=/tmp/fill/home
mkdir -p "$HOME"
while read -r kind bits table; do RECIPE_FORCE_CPU=1 RECIPE_CONFIG=$table "$out/nvpaths" reference "$kind" "$bits" "$out"; done < "$out/cases.txt"
rm -rf "$HOME/.cache/recipe"
export RECIPE_DEVICE=nv0 LD_LIBRARY_PATH=/tmp/stand-in out
fill() { RECIPE_CONFIG=$3 RECIPE_FILL_PATH=$4 "$out/nvpaths" run "$1" "$2" "$out" > "/tmp/fill/$1-$2-$3-$4.log" 2>&1 || { echo "fill $* ended with $?"; tail -5 "/tmp/fill/$1-$2-$3-$4.log"; }; }
export -f fill
# The first path of a case compiles the case's candidates as well.
awk '{print $0, ($2 == 8 ? "int32" : "convert")}' "$out/cases.txt" | xargs -P 3 -L 1 bash -c 'fill "$@"' fill
awk '{n = split($2 == 8 ? "fp32 int16 int16-halves dp4a" : "mantissa", path, " "); for (i = 1; i <= n; i++) print $0, path[i]}' "$out/cases.txt" | xargs -P 5 -L 1 bash -c 'fill "$@"' fill
cp "$here/run.sh" "$out/"
find "$HOME/.cache/recipe/native" -name 'artifact.*' | sed 's/.*artifact\.//' | sort | uniq -c
rm -f "$out"/*.gguf
tar -czf "$out/native.tar.gz" -C "$HOME/.cache/recipe" native
ls -la "$out"
