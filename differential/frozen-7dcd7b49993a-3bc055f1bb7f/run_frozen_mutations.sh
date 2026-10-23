#!/usr/bin/env bash
set -u
root=/home/nate/codex/asm-port/recipe-predict/differential/frozen-7dcd7b49993a-3bc055f1bb7f
cd "$root" || exit 1
for mode in negative-rmsnorm negative-rmsnorm-legacy negative-rope negative-attention negative-add; do
	timeout --signal=TERM --kill-after=5s 180 flock -x /home/nate/codex/asm-port/nv4.lock env -u CUDA_VISIBLE_DEVICES CUDA_DEVICE_ORDER=PCI_BUS_ID EXPECTED_GPU_UUID=906e6ede6cded0dd5110d1bb8bf2458d PROOF_LABEL="$mode" ./build/check_transformer_recipe fixtures "$mode" > "results/$mode.log" 2>&1
	status=$?
	printf '%s\n' "$status" > "results/$mode.exit"
	printf 'mode=%s exit=%s\n' "$mode" "$status"
	if [[ $status != 1 ]]; then exit 1; fi
done
mkdir -p prefix-fixtures
: > prefix-fixtures/cases.txt
while IFS= read -r id; do
	if [[ $id == attention-* && $id != attention-h12-kv2-d128-t17-r0 ]]; then
		ln -s ../fixtures/"$id" prefix-fixtures/"$id"
		printf '%s\n' "$id" >> prefix-fixtures/cases.txt
	fi
done < fixtures/cases.txt
timeout --signal=TERM --kill-after=5s 180 flock -x /home/nate/codex/asm-port/nv4.lock env -u CUDA_VISIBLE_DEVICES CUDA_DEVICE_ORDER=PCI_BUS_ID EXPECTED_GPU_UUID=906e6ede6cded0dd5110d1bb8bf2458d PROOF_LABEL=tile-u32max ATTENTION_KEY_TILE=4294967295 ./build/check_transformer_recipe prefix-fixtures positive > results/tile-u32max.log 2>&1
status=$?
printf '%s\n' "$status" > results/tile-u32max.exit
printf 'key_tile=4294967295 exit=%s\n' "$status"
exit "$status"
