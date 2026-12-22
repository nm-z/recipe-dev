#!/bin/bash
# Scratch branch for #979: decodes two model families per storage mix and keeps the lines that hold each node's
# format, local shape and clock. One run at a time: a second one would share the processors and spoil the clocks.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p evidence models
export RECIPE_FORCE_CPU=1 RECIPE_TRACE=1 RECIPE_TRACE_REUSE=1 STEPS=17
quants="UD-IQ1_S UD-IQ2_M IQ4_NL"
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "models/$2.gguf" "https://huggingface.co/unsloth/$1/resolve/main/$2.gguf"; }
for quant in $quants; do
	fetch Llama-3.2-1B-Instruct-GGUF "Llama-3.2-1B-Instruct-$quant" &
	fetch Qwen3-0.6B-GGUF "Qwen3-0.6B-$quant" &
done
wait
{ echo "commit $(git -C "$here" rev-parse HEAD^)"; sha256sum recipe.rs amd-nv-cpu.ll; clang --version | head -1; lscpu; free -g; (cd models && sha256sum *.gguf); } > evidence/machine.txt
head -30 evidence/machine.txt
for pass in 1 2; do
	for quant in $quants; do
		for model in Llama-3.2-1B-Instruct Qwen3-0.6B; do
			name=$model-$quant
			SECONDS=0
			RECIPE_INPUT=$PWD/models/$name.gguf RECIPE_TRACE_PATH=$PWD/models/full.trace timeout 400 ./target/release/recipe "$here/capture.rs" > "evidence/$name.$pass.log" 2>&1
			echo "$name pass $pass ended with $? after $SECONDS s: $(tail -1 "evidence/$name.$pass.log" | cut -c1-300)"
			grep -E '^(precision node|clocks window|exchange phase)' models/full.trace | gzip > "evidence/$name.$pass.trace.gz"
			rm -f models/full.trace
		done
	done
done
exit 0
