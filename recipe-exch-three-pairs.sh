#!/usr/bin/env bash
set -euo pipefail
root=/home/nate/codex/flashnext/recipe-exch
for pair in 1 2 3; do
	for variant in raw final; do
		timeout 900 bash /home/nate/codex/flashnext/recipe-exch-run.sh "$variant" "verify-$variant" 0
		cp "$root/verify-$variant/stderr.log" "$root/verify-$variant-pair$pair.log"
	done
done
