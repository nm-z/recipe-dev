#!/bin/bash
# Scratch branch for #979: the held-out error of every stored sum, on the processor as one die and as two.
# One run at a time: a second one would share the processors and spoil the clocks.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p evidence models
export RECIPE_FORCE_CPU=1 RECIPE_TRACE=1 RECIPE_TRACE_REUSE=1
{ sha256sum recipe.rs amd-nv-cpu.ll; clang --version | head -1; lscpu; free -g; df -h .; } > evidence/machine.txt
fetch() { [ -f "models/$2" ] || curl -fsSL --retry 5 --retry-all-errors -o "models/$2" "https://huggingface.co/$1/resolve/main/$2"; }
one() {
	local file=$1 device=$2 name=${1%.gguf}.$2
	SECONDS=0
	RECIPE_INPUT=$PWD/models/$file RECIPE_TRACE_PATH=$PWD/models/full.trace timeout 500 ./target/release/recipe run "$here/capture.rs" --device "$device" --ctx 64 > "evidence/$name.log" 2>&1
	echo "== $name ended with $? after $SECONDS s: $(grep -m1 '^prompt' "evidence/$name.log")"
	grep -P '^error\t.*\tall\t' "evidence/$name.log" || tail -5 "evidence/$name.log" | cut -c1-400
	grep '^format error' models/full.trace > "evidence/$name.errors"
	grep -E '^(precision node|clocks window|exchange phase|native schedule)' models/full.trace | gzip > "evidence/$name.trace.gz"
	rm -f models/full.trace
}
for quant in Q4_K_M Q8_0 UD-IQ2_M Q5_K_M; do
	for model in Llama-3.2-1B-Instruct Qwen3-0.6B; do
		fetch "unsloth/$model-GGUF" "$model-$quant.gguf" || echo "cannot fetch $model-$quant"
		one "$model-$quant.gguf" cpu
		one "$model-$quant.gguf" cpu.cpu
		rm -f "models/$model-$quant.gguf"
	done
done
fetch RichardErkhov/Qwen_-_Qwen1.5-MoE-A2.7B-Chat-gguf Qwen1.5-MoE-A2.7B-Chat.Q2_K.gguf && one Qwen1.5-MoE-A2.7B-Chat.Q2_K.gguf cpu
rm -rf models
exit 0
