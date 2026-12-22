#!/bin/bash
# Runs a check of issue #1044 on corpus models on the processor.
# Usage: corpus.sh MODEL...	each a name of the table below; without a name the table is printed.
# Environment:
#	CORPUS_CHECK	decode (default) holds every logit of a greedy decode against llama.cpp, edit runs
#			edit-property.sh and train runs train-check.sh on each model
#	RECIPE_BIN	recipe binary (default: target/release/recipe)
#	CORPUS_STEPS	tokens to decode (default: 1024)
#	CORPUS_WORK	folder for downloads and records (default: a new one, removed at the end)
#	CORPUS_OUT	folder that receives one log and one node table for each model (default: evidence)
#	CORPUS_CONFIG	precision table of the run (default: the one Cargo.toml names)
#	CORPUS_FP32	1 also compares with llama.cpp on the same weights unpacked to fp32, without its int8 rounding
# Ends with 1 when a check of one model fails.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
here=$(cd "$(dirname "$0")" && pwd)
steps=${CORPUS_STEPS:-1024}
prompt="The capital of France is"
tag=b10705
tag_sha256=12fa9a50893f7082c8f6f6d5f76506bbe602b67578a917fd80542a168ac3b0a8
table() { cat <<'TABLE'
smollm2-135m-q8	bartowski/SmolLM2-135M-Instruct-GGUF	SmolLM2-135M-Instruct-Q8_0.gguf	5a1395716f7913741cc51d98581b9b1228d80987a9f7d3664106742eb06bba83
gemma-3-270m-q8	ggml-org/gemma-3-270m-it-GGUF	gemma-3-270m-it-Q8_0.gguf	0ef57d2c838458a1952664260dcba38e5bdda37494f3af732f06e4add24068e3
llama-3.2-1b-q4	bartowski/Llama-3.2-1B-Instruct-GGUF	Llama-3.2-1B-Instruct-Q4_K_M.gguf	6f85a640a97cf2bf5b8e764087b1e83da0fdb51d7c9fab7d0fece9385611df83
llama-3.2-1b-q8	bartowski/Llama-3.2-1B-Instruct-GGUF	Llama-3.2-1B-Instruct-Q8_0.gguf	432f310a77f4650a88d0fd59ecdd7cebed8d684bafea53cbff0473542964f0c3
qwen2.5-0.5b-q4	Qwen/Qwen2.5-0.5B-Instruct-GGUF	qwen2.5-0.5b-instruct-q4_k_m.gguf	74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db
qwen2.5-0.5b-q8	Qwen/Qwen2.5-0.5B-Instruct-GGUF	qwen2.5-0.5b-instruct-q8_0.gguf	ca59ca7f13d0e15a8cfa77bd17e65d24f6844b554a7b6c12e07a5f89ff76844e
qwen3-0.6b-q4	unsloth/Qwen3-0.6B-GGUF	Qwen3-0.6B-Q4_K_M.gguf	ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a
qwen3-0.6b-q8	unsloth/Qwen3-0.6B-GGUF	Qwen3-0.6B-Q8_0.gguf	e150ed544dfe6016930c026a93913a5e3184181ebfe6ab2223ae01dd0491784c
gemma-3-1b-q4	ggml-org/gemma-3-1b-it-GGUF	gemma-3-1b-it-Q4_K_M.gguf	8ccc5cd1f1b3602548715ae25a66ed73fd5dc68a210412eea643eb20eb75a135
gemma-3-1b-q8	ggml-org/gemma-3-1b-it-GGUF	gemma-3-1b-it-Q8_0.gguf	b205840c5dcef55078e37d344677869a714ffd42a4ae448c48dcfb52e4bb10d5
qwen3.5-0.8b-q4	unsloth/Qwen3.5-0.8B-GGUF	Qwen3.5-0.8B-Q4_K_M.gguf	bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517
qwen3.5-0.8b-q8	unsloth/Qwen3.5-0.8B-GGUF	Qwen3.5-0.8B-Q8_0.gguf	0ad885ffd4bb022fc4f0d33a3308fa108ef8613159d3b3a67e23abca056b7a6c
gemma-4-e2b-q4	unsloth/gemma-4-E2B-it-GGUF	gemma-4-E2B-it-Q4_K_M.gguf	740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8
phi-3.5-mini-q4	bartowski/Phi-3.5-mini-instruct-GGUF	Phi-3.5-mini-instruct-Q4_K_M.gguf	e4165e3a71af97f1b4820da61079826d8752a2088e313af0c7d346796c38eff5
phi-3.5-mini-q8	bartowski/Phi-3.5-mini-instruct-GGUF	Phi-3.5-mini-instruct-Q8_0.gguf	76fbf02f6fe92af57dbd818409bc8a0240026f1f3609bb405c3be94c973fb823
mistral-7b-q4	bartowski/Mistral-7B-Instruct-v0.3-GGUF	Mistral-7B-Instruct-v0.3-Q4_K_M.gguf	1270d22c0fbb3d092fb725d4d96c457b7b687a5f5a715abe1e818da303e562b6
mistral-7b-q8	bartowski/Mistral-7B-Instruct-v0.3-GGUF	Mistral-7B-Instruct-v0.3-Q8_0.gguf	404857e776114baada71a08ebd3bba79d721ec7fca99705e7e7b892ae8bc583f
rnj-1-q4	lmstudio-community/rnj-1-instruct-GGUF	rnj-1-instruct-Q4_K_M.gguf	20db36d08f35e2fd83a8214787c22e9a7e74765c6d3fee65698a5e60d870ad26
rnj-1-q8	lmstudio-community/rnj-1-instruct-GGUF	rnj-1-instruct-Q8_0.gguf	3dcd7e9a84ff3223cf9cde6b89f4cd7edd9682a0c2819188e3c0d79b03722c36
TABLE
}
[ $# -gt 0 ] || { table; exit 0; }

check=${CORPUS_CHECK:-decode}
case $check in decode|edit|train) ;; *) echo "CORPUS_CHECK is decode, edit or train" >&2; exit 2 ;; esac
bin=$(realpath "${RECIPE_BIN:-target/release/recipe}") || exit 2
out=${CORPUS_OUT:-evidence}
mkdir -p "$out"
out=$(realpath "$out")
if [ -n "${CORPUS_WORK:-}" ]; then
	work=$CORPUS_WORK
	mkdir -p "$work"
else
	work=$(mktemp -d)
	trap 'rm -rf "$work"' EXIT
fi
cd "$work" || exit 2
fetch() { curl -fsSL --retry 5 --retry-all-errors -o "$1" "$2" && { [ -z "${3:-}" ] || echo "$3  $1" | sha256sum -c --quiet -; }; }

reference=$work/llama-$tag
if [ "$check" = decode ] && [ ! -x "$work/llama-bound" ]; then
	source=https://raw.githubusercontent.com/ggml-org/llama.cpp/$tag
	mkdir -p "$work/include"
	fetch llama.tar.gz "https://github.com/ggml-org/llama.cpp/releases/download/$tag/llama-$tag-bin-ubuntu-x64.tar.gz" "$tag_sha256" && tar -xzf llama.tar.gz || exit 2
	fetch include/llama.h "$source/include/llama.h" || exit 2
	for header in ggml ggml-alloc ggml-backend ggml-cpu ggml-opt gguf; do fetch "include/$header.h" "$source/ggml/include/$header.h" || exit 2; done
	clang -std=c11 -O2 -march=native -Wall -Wextra -Iinclude -o llama-bound "$here/llama-bound.c" -L"$reference" -lllama -lggml -lggml-base -lm -Wl,-rpath,"$reference" || exit 2
fi
printf '%s' "$prompt" > prompt.txt

one() {
	local name=$1 repository=$2 file=$3 sum=$4 ours theirs code
	[ -f "$file" ] || fetch "$file" "https://huggingface.co/$repository/resolve/main/$file" "$sum" || { echo "$file cannot be fetched"; return 1; }
	case $check in
		edit) RECIPE_BIN=$bin RECIPE_EDIT_GGUF=$work/$file EDIT_PROPERTY_DIR=$work/edit-$name bash "$here/edit-property.sh"; return ;;
		train) RECIPE_BIN=$bin RECIPE_TRAIN_GGUF=$work/$file RECIPE_TRAIN_WORK=$work/train-$name bash "$here/train-check.sh"; return ;;
	esac
	SECONDS=0
	RECIPE_CORPUS_GGUF=$work/$file RECIPE_CORPUS_STEPS=$steps RECIPE_CORPUS_NODES=$out/$name.nodes.tsv RECIPE_REFERENCE_WRITE=$work/record \
		RNJ_PROMPT_FILE=$work/prompt.txt RNJ_RAW_PROMPT=1 RECIPE_FORCE_CPU=1 \
		"$bin" run "$here/corpus.rs" --device cpu --ctx $((steps + 16)) ${CORPUS_CONFIG:+--cfg "$CORPUS_CONFIG"} 2>&1 | tee ours.log
	code=${PIPESTATUS[0]}
	echo "recipe ended with $code after $SECONDS s"
	[ "$code" = 0 ] || return 1
	SECONDS=0
	./llama-bound "$file" record "$prompt" "$(nproc)" "$reference" 2>&1 | tee theirs.log
	code=${PIPESTATUS[0]}
	echo "llama.cpp ended with $code after $SECONDS s"
	ours=$(sed -n 's/^recipe input ids //p' ours.log)
	theirs=$(sed -n 's/^llama.cpp input ids //p' theirs.log)
	[ "$ours" = "$theirs" ] || { echo "the input ids differ"; return 1; }
	if [ "${CORPUS_FP32:-0}" = 1 ]; then
		LD_LIBRARY_PATH=$reference "$reference/llama-quantize" --allow-requantize "$file" fp32.gguf F32 > quantize.log 2>&1 || { tail -n 5 quantize.log; return 1; }
		./llama-bound fp32.gguf record "$prompt" "$(nproc)" "$reference" 2>&1 | sed 's/^bound\t/fp32 bound\t/'
		[ "${PIPESTATUS[0]}" != 2 ] || code=2
		rm -f fp32.gguf
	fi
	return "$code"
}

echo "recipe $(git -C "$root" rev-parse HEAD 2>/dev/null || echo unknown), $(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1)"
failed=0
for name; do
	row=$(table | awk -F'\t' -v name="$name" '$1 == name')
	[ -n "$row" ] || { echo "$name is not in the table"; failed=1; continue; }
	IFS=$'\t' read -r _ repository file sum <<< "$row"
	echo "== $name"
	one "$name" "$repository" "$file" "$sum" > >(tee "$out/$name.log") 2>&1 || failed=1
	wait $!
	rm -f record
	[ -n "${CORPUS_WORK:-}" ] || rm -f "$file"
done
echo "== summary"
for name; do
	line=$(sed -n 's/^\(fp32 \)\{0,1\}bound\t/\1/p' "$out/$name.log" 2>/dev/null)
	printf '%s\t%s\n' "$name" "${line:-$(tail -n 1 "$out/$name.log" 2>/dev/null)}"
done
exit $failed
