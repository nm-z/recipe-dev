#!/bin/bash
# Run branch of issue #1092, never merged. It builds murky and murky with patches/parts.diff (equal blocks once, unrolled
# normalize statistics) with every backend, hands out both corpus programs in evidence/gpu, and compares compile time,
# speed and logits of the two on the processor. The program of patches/attention.diff is for a card alone.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$PWD
work=$(mktemp -d)
out=$root/evidence/gpu
mkdir -p "$out" /opt/rocm/lib/llvm/bin /opt/cuda "$root/evidence/ir"
pacman -S --noconfirm --needed rocm-device-libs patch > "$work/pacman.log" 2>&1 || { tail -n 5 "$work/pacman.log"; exit 2; }
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
curl -fsSL --retry 5 --retry-all-errors -o /tmp/nvcc.tar.xz https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /tmp/nvcc.tar.xz" | sha256sum -c - || exit 2
tar -xJf /tmp/nvcc.tar.xz -C /opt/cuda --strip-components=1 && rm /tmp/nvcc.tar.xz
tree() { echo "$work/$1"; }
for name in murky parts attention; do
	mkdir -p "$work/$name/data"
	tar -cf - --exclude=./target --exclude=./data --exclude=./evidence . | tar -xf - -C "$work/$name"
	[ "$name" = murky ] || (cd "$work/$name" && patch -p1 --no-backup-if-mismatch < "$here/patches/$name.diff") || exit 2
done
for name in murky parts attention; do
	(
		cd "$(tree $name)" && cargo build --release --lib --bin recipe 2>&1 | tail -n 1
		ls target/release/build/recipe-*/out/ | sed -n 's/^recipe-\(amd\|cpu\|nvidia\).*\.ll$/\1/p' | sort | uniq -c | tr '\n' ' '
		rustc --edition=2024 -C strip=symbols "$here/corpus.rs" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$out/corpus-$name" && echo "program $name"
	) > "$work/$name.build" 2>&1 &
done
wait
cat "$work/murky.build" "$work/parts.build" "$work/attention.build"
[ -x "$out/corpus-murky" ] && [ -x "$out/corpus-parts" ] || exit 2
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
		"$(tree "$2")/target/release/recipe" run "$here/corpus.rs" --device cpu --ctx 128 > "$work/$1.log" 2>&1 || { echo "$1 failed"; tail -n 20 "$work/$1.log" | cut -c1-400; gzip -9 < "$CLANG_LOG.ll" > "$root/evidence/ir/$1.ll.gz"; return 1; }
	printf '%s\t%s\t%s\t%s\n' "$1" "$(tr '\n' ';' < "$CLANG_LOG")" "$(sed -n 's/^speed\t//p' "$work/$1.log")" "$(sha256sum "$work/$1.record" | cut -c1-16)"
}
for model in qwen3 qwen3.5; do
	for round in 1 2; do
		one "$model-murky-$round" murky "$model"
		one "$model-parts-$round" parts "$model"
	done
	cmp "$work/$model-murky-1.record" "$work/$model-parts-1.record" && echo "$model: the logits are equal bit for bit"
done
rm /usr/bin/clang && ln -s "$real" /usr/bin/clang
ls -l "$out"
