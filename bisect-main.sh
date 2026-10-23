#!/bin/bash
# Run each per-block worktree's binary with the old declaration and MTP2; report tokens vs reference.
run=/home/nate/codex/flash-runtime
stop() {
	if [[ -s $run/cli.pid ]] && kill -0 "$(cat $run/cli.pid)" 2>/dev/null; then
		printf '/exit\n' > $run/input.fifo
		for _ in $(seq 30); do kill -0 "$(cat $run/cli.pid)" 2>/dev/null || break; sleep 1; done
		kill -0 "$(cat $run/cli.pid)" 2>/dev/null && kill -9 "$(cat $run/cli.pid)"
	fi
	[[ -s $run/fifo-holder.pid ]] && kill "$(cat $run/fifo-holder.pid)" 2>/dev/null
}
for w in "$@"; do
	stop
	RECIPE_REPO=/home/nate/work/fl-derive RECIPE_MAXRREG=128 RECIPE_WORKER_MAXRREG=128 RECIPE_WORKER_CTAS_PER_SM=2 bash /home/nate/codex/derive-probe/launch.sh target > /dev/null
	cli=$(cat $run/cli.pid); s=$SECONDS; state=ready
	until rg -q "resident weights" $run/runtime.log; do
		if ! kill -0 $cli 2>/dev/null || rg -q panicked $run/runtime.log; then state="failed: $(rg -A1 panicked $run/runtime.log | tail -1 | cut -c1-160)"; break; fi
		(( SECONDS - s < 600 )) || { state=timeout; break; }
		sleep 2
	done
	if [[ $state == ready ]]; then
		id=$(date +%Y%m%dT%H%M%S)-bisect-$w
		out=$(cd /home/nate/codex/recipe-lead && bash ./measure-v9.sh $id 2 32 2>&1 | tail -1)
		if awk -F'\t' 'NR>1{print $3}' /home/nate/codex/recipe-lead/measurements/$id.ids.tsv 2>/dev/null | cmp -s - /home/nate/codex/recipe-lead/rotary/tfbundle/rotary.ids; then state="TOKENS-MATCH ($out)"; else state="TOKENS-DIFFER ($out)"; fi
	fi
	echo "$w: $state"
done
