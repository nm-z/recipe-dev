#!/bin/bash
# The small shared-cache model against its reference, then Gemma 4 from its file against llama.cpp, for #1162. Not for merging.
set -uo pipefail
status=0; mkdir -p work evidence
for config in "" llamacpp; do
	RECIPE_FORCE_CPU=1 RECIPE_SUITE_ROOT=$PWD/.github/runtime RECIPE_SUITE_WORK=$PWD/work RECIPE_EVIDENCE=$PWD/evidence/shared-cache.json ${config:+env RECIPE_CONFIG=$config} \
		target/release/recipe run .github/runtime/suite.rs -- --shared-cache 2>&1 | tee "evidence/shared-cache-${config:-default}.log" | tail -30
	[ "${PIPESTATUS[0]}" = 0 ] || status=1
done
CORPUS_FP32=1 CORPUS_STEPS=128 bash .github/runtime/corpus.sh gemma-4-e2b-q4 || status=1
exit $status
