#!/usr/bin/env bash
set -euo pipefail

deadline_utc='2026-10-01 06:55:00 UTC'
deadline_epoch=$(date -u -d "$deadline_utc" +%s)
cutoff_guard_seconds=2

remaining_seconds() {
	local now remaining
	now=$(date +%s)
	remaining=$((deadline_epoch - now - cutoff_guard_seconds))
	if (( remaining <= 0 )); then
		return 1
	fi
	printf '%s\n' "$remaining"
}

require_time() {
	local stage=$1
	if ! remaining_seconds >/dev/null; then
		printf 'GPU cutoff reached; refusing %s (deadline %s)\n' "$stage" "$deadline_utc" >&2
		return 124
	fi
}

require_time 'pair start' || exit $?

tag=$1
kind=$2
devices=$3
order=${4:-before-first}
case "$order" in
	before-first|after-first) ;;
	*)
		printf 'unsupported pair order: %s\n' "$order" >&2
		exit 2
		;;
esac

wait_for_lock() {
	local name=$1
	local fd=$2
	local remaining
	local status
	if ! remaining=$(remaining_seconds); then
		printf 'GPU cutoff reached before acquiring %s\n' "$name" >&2
		return 124
	fi
	if flock -x -w "$remaining" "$fd"; then
		:
	else
		status=$?
		printf 'Could not acquire %s within %s seconds; refusing the pair (exit status %s)\n' "$name" "$remaining" "$status" >&2
		return "$status"
	fi
	require_time "starting after acquiring $name"
}

cd /home/nate/codex/flashnext

root=/home/nate/codex/flashnext/fence/headsplit-results
mkdir -p "$root"

if [[ ".$devices." == *".nv1."* ]]; then
	exec 9>/home/nate/codex/flashnext/nv1.lock
	wait_for_lock nv1.lock 9 || exit $?
fi
exec 8>/home/nate/codex/flashnext/nv25.lock
wait_for_lock nv25.lock 8 || exit $?

baseline=/home/nate/codex/flashnext/fence/night-target/release
updated=/home/nate/codex/flashnext/headsplit-978-target/release
baseline_templates="$baseline/build/recipe-d21c7d6c08a2569b/out"
updated_templates="$updated/build/recipe-d21c7d6c08a2569b/out"
model_path=
vocabulary=
budget=
probe_blocks=
prompt_ids=
if [ "$kind" = fn4 ]; then
	model_path=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
	vocabulary=248320
	budget=32
	probe_blocks=4
	before_home=/home/nate/codex/flashnext/fence/home-fn4
	after_home=/home/nate/codex/flashnext/fence/home-fn4
elif [ "$kind" = qwen2 ]; then
	model_path=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
	vocabulary=151936
	budget=24
	IFS= read -r prompt_ids < /home/nate/codex/flashnext/ab/qwen2.ids
	before_home=/home/nate/codex/flashnext/fence/home-before
	after_home=/home/nate/codex/flashnext/fence/home-after
else
	echo "unsupported model kind: $kind" >&2
	exit 2
fi

run_one() {
	local phase=$1
	local binary=$2
	local templates=$3
	local run_home=$4
	local remaining status
	local log="$root/$tag-$phase"
	local command="/home/nate/codex/flashnext/$binary"
	if ! remaining=$(remaining_seconds); then
		printf 'GPU cutoff reached before %s phase; refusing to start it\n' "$phase" >&2
		return 124
	fi
	if [ "$kind" = fn4 ]; then
		if timeout --signal=KILL "${remaining}s" env PATH=/usr/bin:/bin HOME="$run_home" MODEL="$model_path" VOCAB="$vocabulary" BUDGET="$budget" PROBE_BLOCKS="$probe_blocks" RECIPE_TEMPLATE_ROOT="$templates" "$command" run bench-ids.rs --cfg stored --device "$devices" > "$log.out" 2> "$log.err"; then
			return 0
		else
			status=$?
		fi
	else
		if timeout --signal=KILL "${remaining}s" env PATH=/usr/bin:/bin HOME="$run_home" MODEL="$model_path" VOCAB="$vocabulary" IDS="$prompt_ids" BUDGET="$budget" RECIPE_TEMPLATE_ROOT="$templates" "$command" run bench-ids.rs --cfg stored --device "$devices" > "$log.out" 2> "$log.err"; then
			return 0
		else
			status=$?
		fi
	fi
	if ! remaining_seconds >/dev/null; then
		printf 'GPU cutoff stopped the %s phase for pair %s\n' "$phase" "$tag" >&2
	else
		printf '%s phase failed for pair %s with exit status %s\n' "$phase" "$tag" "$status" >&2
	fi
	return "$status"
}

if [ "$order" = after-first ]; then
	run_one after headsplit-978-target/release/recipe "$updated_templates" "$after_home"
	run_one before fence/night-target/release/recipe "$baseline_templates" "$before_home"
else
	run_one before fence/night-target/release/recipe "$baseline_templates" "$before_home"
	run_one after headsplit-978-target/release/recipe "$updated_templates" "$after_home"
fi

flock -u 8
if [[ ".$devices." == *".nv1."* ]]; then
	flock -u 9
fi

before_ids=$(rg -o '^ids=.*' "$root/$tag-before.err" | tail -n 1)
after_ids=$(rg -o '^ids=.*' "$root/$tag-after.err" | tail -n 1)
before_rate=$(rg -o 'tg_tok_s=[0-9.]+' "$root/$tag-before.err" | tail -n 1 | cut -d= -f2)
after_rate=$(rg -o 'tg_tok_s=[0-9.]+' "$root/$tag-after.err" | tail -n 1 | cut -d= -f2)
before_split=$(rg -o 'split=\[[^]]*\]' "$root/$tag-before.err" | head -n 1 | cut -d= -f2)
after_split=$(rg -o 'split=\[[^]]*\]' "$root/$tag-after.err" | head -n 1 | cut -d= -f2)
if [ "$before_ids" = "$after_ids" ]; then
	ids_match=yes
else
	ids_match=no
fi
before_hash=$(printf '%s\n' "$before_ids" | sha256sum | cut -c1-12)
after_hash=$(printf '%s\n' "$after_ids" | sha256sum | cut -c1-12)
summary="issue=#978 pair=$tag devices=$devices before_split=$before_split before_tg_tok_s=$before_rate after_split=$after_split after_tg_tok_s=$after_rate ids_match=$ids_match before_ids_sha256=$before_hash after_ids_sha256=$after_hash"
printf '%s\n' "$summary" | tee -a "$root/summary.txt"
if [ "$ids_match" != yes ]; then
	exit 3
fi
