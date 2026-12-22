#!/usr/bin/env bash
# A small public model with a draft head, through Recipe and through a released llama.cpp, on the processor.
set -uo pipefail
export OUT="$PWD/evidence/draft" BUDGET=48 GGUF=/tmp/model.gguf MTP=/tmp/model.gguf RUST_BACKTRACE=1
mkdir -p "$OUT" /tmp/llama
pacman -S --noconfirm --needed jq curl > /dev/null
nproc; grep -m1 'model name' /proc/cpuinfo; free -g | sed -n 2p
curl -sfL -o "$GGUF" https://huggingface.co/unsloth/Qwen3.5-0.8B-MTP-GGUF/resolve/main/Qwen3.5-0.8B-Q8_0.gguf
curl -sfL https://github.com/ggml-org/llama.cpp/releases/download/b13597/llama-b13597-bin-ubuntu-x64.tar.gz | tar -xz -C /tmp/llama
stat -c 'model %s bytes' "$GGUF"
echo "== recipe"
timeout 900 "$RECIPE_BINARY" run .github/run/draft.rs --device cpu 2>&1 | tail -80
echo "== llama.cpp"
server="$(find /tmp/llama -name llama-server -type f | head -1)"
export LD_LIBRARY_PATH="$(dirname "$server")"
timeout 400 bash .github/run/llama.sh "$server" "$GGUF" "$OUT" "$BUDGET" "$(sed -n 's/^draft-positions = //p' Cargo.toml)" 2>&1 | tail -60
echo "== ids"
for file in plain drafted llama-plain llama-drafted; do sed "s/^/$file /" "$OUT/$file.ids"; done
