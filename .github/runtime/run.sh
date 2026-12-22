#!/usr/bin/env bash
# A small public model with a draft head on the processor: Recipe built for 4, 1, 2 and 3 drafts for each window,
# and a released llama.cpp with the same prompt ids. It reports and never fails the job, so the suite still runs.
set -uo pipefail
here="$PWD/evidence/draft"
export BUDGET=96 GGUF=/tmp/model.gguf MTP=/tmp/model.gguf RUST_BACKTRACE=1 RECIPE_FORCE_CPU=1
mkdir -p "$here" /tmp/llama
pacman -S --noconfirm --needed jq curl > /dev/null
{
	nproc; grep -m1 'model name' /proc/cpuinfo; free -g | sed -n 2p
	curl -sfL -o "$GGUF" https://huggingface.co/unsloth/Qwen3.5-0.8B-MTP-GGUF/resolve/main/Qwen3.5-0.8B-Q8_0.gguf
	curl -sfL https://github.com/ggml-org/llama.cpp/releases/download/b13597/llama-b13597-bin-ubuntu-x64.tar.gz | tar -xz -C /tmp/llama
	stat -c 'model %s bytes' "$GGUF"
	server="$(find /tmp/llama -name llama-server -type f | head -1)"
	for drafts in 4 1 2 3; do
		export OUT="$here/$drafts"; mkdir -p "$OUT"
		echo "== recipe, $drafts drafts"
		if [ "$drafts" = 4 ]; then binary=./target/release/recipe; else
			sed -i "s/^draft-positions = .*/draft-positions = $drafts/" Cargo.toml
			CARGO_TARGET_DIR=/tmp/drafts-$drafts cargo build --release --lib --bin recipe > "$OUT/build.log" 2>&1 || tail -20 "$OUT/build.log"
			binary=/tmp/drafts-$drafts/release/recipe
		fi
		timeout 420 "$binary" run .github/run/draft.rs --device cpu; echo "exit $?"
		echo "== llama.cpp, $drafts drafts"
		LD_LIBRARY_PATH="$(dirname "$server")" timeout 300 bash .github/run/llama.sh "$server" "$GGUF" "$OUT" "$BUDGET" "$drafts"
		for file in plain drafted llama-plain llama-drafted; do sed "s/^/$file /" "$OUT/$file.ids"; done > "$OUT/ids"
	done
	sed -i 's/^draft-positions = .*/draft-positions = 4/' Cargo.toml
} 2>&1 | tee "$here/measure.log"
exit 0
