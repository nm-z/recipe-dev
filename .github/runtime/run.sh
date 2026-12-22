#!/bin/bash
# Run branch of issue #262, never merged. For each script in .github/runtime/programs/ it hands out
#	evidence/cpu	the program and the launcher as this job built them, and the finished processor kernels of the program,
#			made for the processor and the compiler that programs/processor.* describe
#	evidence/gpu	the program and the launcher built with the AMD and NVIDIA templates
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cpu=$PWD/evidence/cpu gpu=$PWD/evidence/gpu
mkdir -p "$cpu" "$gpu" /tmp/kernels
awk 'BEGIN { print "a,b,target"; for (i = 0; i < 4096; i++) { a = (i % 64) / 32 - 1; b = int(i / 64) / 32 - 1; printf "%.6f,%.6f,%.6f\n", a, b, 2 * a - 3 * b + 1 } }' > "$cpu/rows.csv"
cp target/release/recipe "$cpu/"
for script in "$here"/programs/*.rs; do rustc --edition=2024 "$script" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$cpu/$(basename "$script" .rs)"; done
clang=$(readlink -f /usr/bin/clang)
restore() { ln -sfn "$clang" /usr/bin/clang; }
trap restore EXIT
rm /usr/bin/clang
cat > /usr/bin/clang <<T
#!/bin/bash
# Names the processor and the compiler of another machine, and compiles for it.
[ "\${1:-}" = --version ] && exec cat $here/programs/processor.version
case " \$* " in *" -march=native "*" -### "*) cat $here/programs/processor.native >&2; exit 0;; esac
exec -a clang $clang "\$@"
T
chmod +x /usr/bin/clang
for program in "$cpu"/*; do
	[ -x "$program" ] && [ "$(basename "$program")" != recipe ] || continue
	(cd "$cpu" && HOME=/tmp/kernels RECIPE_FORCE_CPU=1 RUN_SECONDS=1 timeout 300 "$program") || echo "$(basename "$program") ended with $? here"
done
restore
cp -r /tmp/kernels/.cache "$cpu/cache"; find "$cpu/cache" -type f | head -20

mkdir -p /opt/rocm/lib/llvm/bin /opt/cuda
pacman -S --noconfirm --needed rocm-device-libs > "$gpu/pacman.log" 2>&1
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c -
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1
export CARGO_TARGET_DIR=/tmp/gpu
cargo build --release --lib --bin recipe
cp /tmp/gpu/release/recipe "$gpu/"
for script in "$here"/programs/*.rs "$here/suite.rs"; do rustc --edition=2024 "$script" --extern recipe=/tmp/gpu/release/librecipe.rlib -L dependency=/tmp/gpu/release/deps -o "$gpu/$(basename "$script" .rs)"; done
# The suite after this script builds and runs without the tools of the cards.
rm -rf /opt/rocm /opt/cuda; ls -la "$cpu" "$gpu"
