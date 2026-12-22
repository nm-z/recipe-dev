#!/bin/bash
# Run branch of issue #674, never merged: Recipe with the NVIDIA path, its compilers replaced by a program that
# answers questions, writes the command down and compiles nothing. The modules it leaves are compiled in a second run.
set -euo pipefail
mkdir -p evidence
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/evidence/rx
tools=/tmp/recipe-674
mkdir -p "$out" "$tools" /opt/cuda/nvvm/libdevice
cat > "$tools/clang" <<'W'
#!/bin/bash
case " $* " in *" --version "*|*" -### "*) exec /usr/bin/clang "$@";; esac
{ printf '%q ' "$@"; echo; } >> "$(dirname "$0")/refused.log"
echo "no compiler runs on this machine" >&2
exit 1
W
chmod +x "$tools/clang"
touch /opt/cuda/nvvm/libdevice/libdevice.10.bc
cp Cargo.toml /tmp/Cargo.toml.kept
sed -i -E "s|^((cpu\|nvidia)-compiler = \{ linux = )\"[^\"]*\"|\1\"$tools/clang\"|; s|^nvidia-assembler = .*|nvidia-assembler = \"bin/absent\"|" Cargo.toml
grep -E '^((cpu|nvidia)-compiler|nvidia-assembler)' Cargo.toml
cargo build --release --lib --bin recipe --target-dir /tmp/rx
sed -n '/^fn gguf_text/,/^}/p; /^fn write_stepper_checkpoint/,/^}/p; /^fn stepper_model/,/^}/p; /^fn stepper_ids/p; /^fn prediction_bits/p' "$here/suite.rs" > "$here/programs/fixture.rs"
rustc --edition=2024 -O "$here/programs/rx.rs" --extern recipe=/tmp/rx/release/librecipe.rlib -L dependency=/tmp/rx/release/deps -o "$out/rx"
cp "$tools/clang" "$out/clang"
cp /tmp/Cargo.toml.kept Cargo.toml
clang --version | head -1
ls -l "$out"
