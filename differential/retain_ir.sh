#!/usr/bin/env bash
set -euo pipefail
cd /home/nate/codex/asm-port/recipe-predict/differential
mkdir -p reference-ir
: > reference-ir/origins.tsv
while IFS= read -r id; do
	trace="fixtures/$id/recipe-trace.log"
	if [[ ! -f $trace ]]; then continue; fi
	key=$(awk '$1=="native" && $2=="artifact" { sub(/^key=/,"",$3); print $3; exit }' "$trace")
	if [[ -z $key ]]; then continue; fi
	ir=$(find "/home/nate/.cache/recipe/native/$key" -maxdepth 1 -type f -name '*.ll' -print -quit)
	if [[ -z $ir ]]; then printf '%s\tmissing\n' "$id" >> reference-ir/origins.tsv; continue; fi
	cp "$ir" "reference-ir/$id.ll"
	printf '%s\t%s\n' "$id" "$ir" >> reference-ir/origins.tsv
done < fixtures/cases.txt
sha256sum reference-ir/*.ll > results/reference-ir.sha256
