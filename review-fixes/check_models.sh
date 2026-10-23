#!/usr/bin/env bash
set -euo pipefail
cd /home/nate/codex/asm-port/recipe-fuse
cp recipe recipe-pre-review
cp src/bpe.s bpe-pre-review.s
cp bpe-review.s src/bpe.s
make > review-build.log 2>&1
./recipe tokenize /home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf /home/nate/codex/asm-port/data/wiki.test.raw 2000 > qwen-review.out 2> qwen-review.err
./recipe tokenize /home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf /home/nate/codex/asm-port/data/wiki.test.raw 2000 > flash-review.out 2> flash-review.err
for model in qwen flash; do
	sed -n 's/^ids=//p' "$model-review.err" | tr -d ' ' > "$model-review.ids"
	cmp "$model-reference.ids" "$model-review.ids"
	test "$(tail -1 "$model-review.err")" = 'roundtrip=1'
	test "$(tail -1 "$model-reference.out")" = 'roundtrip=1'
	count=$(tr -cd ',' < "$model-review.ids" | wc -c)
	count=$((count + 1))
	hash=$(sha256sum "$model-review.ids")
	printf 'model=%s cmp_exit=0 ids_count=%s assembly_roundtrip=1 reference_roundtrip=1 ids_sha256=%s\n' "$model" "$count" "${hash%% *}"
done
sha256sum bpe-review.s bpe-review.o build/bpe.o recipe
