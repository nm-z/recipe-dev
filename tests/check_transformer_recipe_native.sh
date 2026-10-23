#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
proof_dir=${RECIPE_38_PROOF_DIR:-build/issue38}
mkdir -p "$proof_dir" build
sources=(tests/check_transformer_recipe.s tests/test_support.s tests/cuda_identity.s src/cuda.s src/cuda_runtime.s src/ptx.s src/ptx_transformer.s src/ptx_attention.s src/rope.s)
objects=()
for source in "${sources[@]}"; do
    object="$proof_dir/$(basename "$source" .s).o"
    as --64 -I . -o "$object" "$source"
    objects+=("$object")
done
ld -o "$proof_dir/check-transformer-recipe" /usr/lib/crt1.o /usr/lib/crti.o "${objects[@]}" \
    -dynamic-linker /lib64/ld-linux-x86-64.so.2 -lc -lm /usr/lib/crtn.o
as --64 -I . -o "$proof_dir/check_fixture_number.o" tests/check_fixture_number.s
ld -o build/check-fixture-number /usr/lib/crt1.o /usr/lib/crti.o "$proof_dir/check_fixture_number.o" \
    -dynamic-linker /lib64/ld-linux-x86-64.so.2 -lc /usr/lib/crtn.o
if [[ ${1:-} == validate-only ]]; then
    "$proof_dir/check-transformer-recipe" --validate-fixtures tests/fixtures/transformer/fixtures positive
    exit
fi
[[ $(hostname -s) == archy ]]
# Evidence is written into a private fixture copy. The source fixtures stay intact.
mkdir -p "$proof_dir/fixture-copy"
cp -a tests/fixtures/transformer/. "$proof_dir/fixture-copy/"
fixture_root="$proof_dir/fixture-copy/fixtures"
exec 8>/home/nate/codex/asm-port/nv0.lock
flock -w 120 8
exec 9>/home/nate/codex/asm-port/nv4.lock
flock -w 120 9
export CUDA_DEVICE_ORDER=PCI_BUS_ID
export CUDA_VISIBLE_DEVICES=4
export EXPECTED_GPU_UUID=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d
printf 'issue=38 gpu_locks=nv0,nv4 expected_uuid=%s fixture_copy=%s\n' "$EXPECTED_GPU_UUID" "$fixture_root"
result=0
for mode in positive negative-rmsnorm negative-rmsnorm-legacy negative-rope negative-attention negative-add; do
    status=0
    timeout --signal=TERM --kill-after=2s 90s stdbuf -oL "$proof_dir/check-transformer-recipe" "$fixture_root" "$mode" > "$proof_dir/$mode.log" 2>&1 || status=$?
    cat "$proof_dir/$mode.log"
    expected=1
    [[ $mode != positive ]] || expected=0
    printf 'mode=%s exit=%u required_exit=%u\n' "$mode" "$status" "$expected"
    [[ $status == "$expected" ]] || result=1
done
sha256sum "$proof_dir/check-transformer-recipe"
printf 'issue38_acceptance_exit=%u\n' "$result"
exit "$result"
