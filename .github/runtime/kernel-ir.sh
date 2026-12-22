#!/bin/bash
# Run branch of issue #1047, never merged: scores a text of one window and of two on the default branch.
here=$(cd "$(dirname "$0")" && pwd)
curl -fsSL --retry 5 -o /tmp/model.gguf https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf || exit 2
echo "ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a  /tmp/model.gguf" | sha256sum -c - || exit 2
for tokens in 100 128 129 200; do
	echo "== $tokens tokens"
	COMPARE_GGUF=/tmp/model.gguf COMPARE_TOKENS=$tokens COMPARE_TEXT=$here/compare.txt RECIPE_FORCE_CPU=1 target/release/recipe run "$here/before.rs" --device cpu 2>&1 | tail -4
done
