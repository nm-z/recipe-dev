#!/usr/bin/env bash
set -u
root=/home/nate/codex/asm-port/recipe-predict/differential/frozen-7dcd7b49993a-3bc055f1bb7f
runtime=/home/nate/codex/flashnext/fence/night-target/release/recipe
templates=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out
cd "$root" || exit 1
export CUDA_DEVICE_ORDER=PCI_BUS_ID
export EXPECTED_GPU_UUID=906e6ede6cded0dd5110d1bb8bf2458d
unset CUDA_VISIBLE_DEVICES
if [[ ${1:-} == --case ]]; then
	case_id=$2
	fixture="$root/fixtures/$case_id"
	./build/check_transformer_recipe --identity 4 > "$fixture/reference-device.log" 2>&1 || exit
	export FIXTURE_ROOT="$fixture" RECIPE_TEMPLATE_ROOT="$templates" RECIPE_TRACE=1 RECIPE_TRACE_PATH="$fixture/recipe-trace.log" RECIPE_TRACE_CHANNELS=0 RECIPE_TRACE_ROW=all RECIPE_TRACE_NODES=0..1000
	"$runtime" run "$root/recipe_reference.rs" --cfg stored --device nv4 > "$fixture/recipe.stdout" 2> "$fixture/recipe.stderr"
	status=$?
	printf '%s\n' "$status" > "$fixture/recipe.exit"
	printf 'case=%s reference_exit=%s\n' "$case_id" "$status"
	exit "$status"
fi
status=0
while IFS= read -r case_id; do
	if [[ -n ${1:-} && $case_id != "$1" ]]; then continue; fi
	if [[ -f "$root/fixtures/$case_id/recipe.exit" ]] && [[ $(cat "$root/fixtures/$case_id/recipe.exit") == 0 ]]; then printf "case=%s reference_exit=0 reused=1\n" "$case_id"; continue; fi
	timeout --signal=TERM --kill-after=5s 180 flock -x /home/nate/codex/asm-port/nv4.lock bash "$root/run_reference.sh" --case "$case_id"
	rc=$?
	if [[ $rc -ne 0 ]]; then status=1; fi
done < "$root/fixtures/cases.txt"
exit "$status"
