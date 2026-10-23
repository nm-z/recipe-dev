#!/usr/bin/env bash
set -euo pipefail
root=/home/nate/codex/flashnext/recipe-exch
trap '/home/nate/codex/flashnext/serve27/start.sh > "$root/server-restart.log" 2>&1' EXIT
/home/nate/codex/flashnext/serve27/stop.sh > "$root/server-stop.log" 2>&1
export MODEL=/home/nate/models/starcoder2/starcoder2-15b-Q4_K_M.gguf
export IDS=610,28319,34789,45,115,731,294,3012,2907,341,329,50,368,525,947,34789,1470,7128,222
export BUDGET=24
for variant in raw final; do
	timeout 1200 bash /home/nate/codex/flashnext/recipe-exch-run.sh "$variant" "starcoder-$variant" 0
done
export MODEL=/home/nate/models/qwen27b/Qwen3.8-27B-UD-IQ2_XXS.gguf
export BUDGET=32
export DRAFT=0
export SCRIPT=draft-check.rs
unset MTP
for variant in raw final; do
	timeout 1200 bash /home/nate/codex/flashnext/recipe-exch-run.sh "$variant" "q27-$variant" 0
done
