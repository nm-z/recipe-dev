#!/usr/bin/env bash
# The same prompt ids through a released llama.cpp server, alone and with the head: llama.sh SERVER GGUF OUT BUDGET DRAFTS
set -euo pipefail
server="$1" gguf="$2" out="$3" budget="$4" drafts="$5"
for label in plain drafted; do
	options=()
	[ "$label" = drafted ] && options=(--spec-type draft-mtp --spec-draft-n-max "$drafts" --spec-draft-p-min 0)
	"$server" -m "$gguf" -c 1024 -np 1 -t "$(nproc)" --port 8123 "${options[@]}" > "$out/llama-$label.log" 2>&1 &
	pid=$!
	for _ in $(seq 120); do curl -sf http://127.0.0.1:8123/health > /dev/null && break; kill -0 "$pid" || break; sleep 1; done
	: > "$out/llama-$label.ids"
	while read -r ids; do
		jq -nc --argjson prompt "[$ids]" --argjson budget "$budget" '{prompt: $prompt, n_predict: $budget, temperature: 0, return_tokens: true, cache_prompt: false}' \
			| curl -sf http://127.0.0.1:8123/completion -H 'Content-Type: application/json' -d @- > "$out/reply.json" || { tail -20 "$out/llama-$label.log"; break; }
		jq -r '.tokens | map(tostring) | join(",")' "$out/reply.json" >> "$out/llama-$label.ids"
		jq -c --arg label "llama-$label" '{label: $label, timings}' "$out/reply.json"
	done < "$out/prompts"
	kill "$pid"; wait "$pid" || true
done
