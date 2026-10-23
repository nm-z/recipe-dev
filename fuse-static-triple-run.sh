#!/usr/bin/env bash
set -euo pipefail
cd /home/nate/codex/flashnext
model=$1
case "$model" in
q2)
	export MODEL=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
	export IDS
	IDS=$(cat ab/qwen2.ids)
	device=nv1
	;;
sc2)
	export MODEL=/home/nate/models/starcoder2/starcoder2-15b-Q4_K_M.gguf
	export IDS=610,28319,34789,45,115,731,294,3012,2907,341,329,50,368,525,947,34789,1470,7128,222
	device=nv2.nv3
	;;
q27)
	export MODEL=/home/nate/models/qwen27b/Qwen3.8-27B-UD-IQ2_XXS.gguf
	export VOCAB=248320
	device=nv2.nv3
	;;
esac
export BUDGET=24
for variant in base segmap static; do
	release=/home/nate/codex/flashnext/fuse-$variant/release
	export PATH=$release:/data/toolchains/rust-arch-1.98.0:/usr/bin:/bin
	export RECIPE_TEMPLATE_ROOT
	RECIPE_TEMPLATE_ROOT=$(find "$release/build" -name recipe-cpu-f32.ll -printf '%h\n' | head -1)
	export HOME=/home/nate/codex/flashnext/fuse-static/pair-$model
	mkdir -p "$HOME"
	recipe run bench-ids.rs --cfg stored --device "$device" > /home/nate/codex/flashnext/fuse-$variant/$model.out 2> /home/nate/codex/flashnext/fuse-$variant/$model.err
done
