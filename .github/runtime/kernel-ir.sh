#!/bin/bash
# Run branch of issue #1092, never merged: compile time and logits with one function for each block and for each distinct block.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$PWD
base=2019a68c9565406f21b500bc5a82d446b7d14a28
work=$(mktemp -d)
mkdir -p "$work/murky/data" "$root/evidence/ir"
tar -cf - --exclude=./target --exclude=./data --exclude=./evidence . | tar -xf - -C "$work/murky"
curl -fsSL -o "$work/murky/recipe.rs" "https://raw.githubusercontent.com/nm-z/recipe-dev/$base/recipe.rs" || exit 2
diff "$work/murky/recipe.rs" recipe.rs | wc -l
(cd "$work/murky" && cargo build --release --lib --bin recipe 2>&1 | tail -n 2) || exit 2
fetch() { curl -fsSL --retry 5 -o "$work/$1.gguf" "https://huggingface.co/$2" && echo "$3  $work/$1.gguf" | sha256sum -c; }
fetch qwen3 unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q8_0.gguf e150ed544dfe6016930c026a93913a5e3184181ebfe6ab2223ae01dd0491784c || exit 2
fetch qwen3.5 unsloth/Qwen3.5-0.8B-GGUF/resolve/main/Qwen3.5-0.8B-Q4_K_M.gguf bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517 || exit 2
printf 'The capital of France is' > "$work/prompt"
echo "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1)"
# The compiler Recipe starts, with its time and a copy of the module it reads.
real=$(readlink -f /usr/bin/clang)
rm /usr/bin/clang
cat > /usr/bin/clang <<W
#!/bin/bash
start=\$(date +%s%N)
$real "\$@"
code=\$?
last=\${!#}
case \$last in *.ll) echo "\$(( (\$(date +%s%N) - start) / 1000000 )) ms, \$(stat -c %s "\$last") bytes, \$(grep -c '^define internal void @recipe_model_block' "\$last") block functions, \$(grep -c '^call void @recipe_model_block' "\$last") block calls" >> "\$CLANG_LOG"; cp "\$last" "\$CLANG_LOG.ll" ;; esac
exit \$code
W
chmod +x /usr/bin/clang
one() { # NAME TREE MODEL
	rm -rf ~/.cache/recipe/native
	export CLANG_LOG=$work/$1.clang
	RECIPE_CORPUS_GGUF=$work/$3.gguf RECIPE_CORPUS_STEPS=96 RECIPE_CORPUS_NODES=$work/$1.nodes RECIPE_REFERENCE_WRITE=$work/$1.record \
		RNJ_PROMPT_FILE=$work/prompt RNJ_RAW_PROMPT=1 RECIPE_FORCE_CPU=1 \
		"$2/target/release/recipe" run "$here/corpus.rs" --device cpu --ctx 128 > "$work/$1.log" 2>&1 || { echo "$1 failed"; tail -n 20 "$work/$1.log"; cp "$CLANG_LOG.ll" "$root/evidence/ir/$1.ll"; return 1; }
	printf '%s\t%s\t%s\t%s\n' "$1" "$(tr '\n' ';' < "$CLANG_LOG")" "$(sed -n 's/^speed\t//p' "$work/$1.log")" "$(sha256sum "$work/$1.record" | cut -c1-16)"
}
for model in qwen3 qwen3.5; do
	for round in 1 2; do
		one "$model-murky-$round" "$work/murky" "$model"
		one "$model-shared-$round" "$root" "$model"
	done
	for tree in murky shared; do gzip -9 < "$work/$model-$tree-1.clang.ll" > "$root/evidence/ir/$model-$tree.ll.gz"; done
	cmp "$work/$model-murky-1.record" "$work/$model-shared-1.record" && echo "$model: the logits are equal bit for bit"
done
rm /usr/bin/clang && ln -s "$real" /usr/bin/clang
