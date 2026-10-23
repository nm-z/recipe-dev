#!/usr/bin/env bash
set -euo pipefail
source_sha=$1
mkdir -p results
actual_sha=$(sha256sum src/gguf.s | cut -d' ' -f1)
if [[ "$actual_sha" != "$source_sha" ]]; then exit 2; fi
sha256sum src/gguf.s src/sys.s src/fmt.s > results/source.sha256
make > results/build.log 2>&1
rustc --edition=2024 -O check_tensor_data.rs -o check_tensor_data -C link-arg=build/gguf.o -C link-arg=build/sys.o -C link-arg=build/fmt.o
rustc --edition=2024 -O gguf-types-reference.rs -o gguf-types-reference
cp ../results/truncated-u32.gguf ../results/truncated-array.gguf results/
snapshot_root=$PWD
sed -i "s@/home/nate/codex/asm-port/recipe-predict/results/@$snapshot_root/results/@" lookup-truncated-check.s lookup-truncated-array-check.s
printf 'source_sha256=%s\nbuild_exit=0\n' "$source_sha" > results/m02-acceptance.txt
p25=/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf
p27=/home/nate/models/qwen27b/Qwen3.8-27B-UD-IQ2_XXS.gguf
fdir=/home/nate/mnt/sentry-models/unsloth/Qwen3.8-Flash-Next-IQ1_S
f1=$fdir/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf
f2=$fdir/Qwen3.8-Flash-Next-UD-IQ1_S-00002-of-00003.gguf
f3=$fdir/Qwen3.8-Flash-Next-UD-IQ1_S-00003-of-00003.gguf
set +e
./check_tensor_data --samples "$p25" "$p27" "$f1" "$f2" "$f3" > results/tensor-address-readback.log 2>&1
samples=$?
./check_tensor_data --fixtures results/fixtures > results/tensor-malformed.log 2>&1
fixtures=$?
readbacks=$(rg -c 'pointer_match=1 descriptor_match=1 head_match=1 tail_match=1' results/tensor-address-readback.log)
[[ "$readbacks" == 12 ]]; sample_count=$?
printf 'samples_exit=%s readbacks=%s fixtures_exit=%s\n' "$samples" "$readbacks" "$fixtures" | tee -a results/m02-acceptance.txt
run_compare() {
	name=$1; shift
	./recipe gguf "$@" > "results/$name.recipe.txt" 2> "results/$name.recipe.err"; a=$?
	./gguf-types-reference . "$@" > "results/$name.rust-ref.txt" 2> "results/$name.rust-ref.err"; b=$?
	cmp -s "results/$name.recipe.txt" "results/$name.rust-ref.txt"; c=$?
	lines=$(wc -l < "results/$name.recipe.txt")
	printf '%s recipe=%s ref=%s cmp=%s lines=%s\n' "$name" "$a" "$b" "$c" "$lines" | tee -a results/m02-acceptance.txt
	return $((a || b || c))
}
run_compare qwen25 "$p25"; q25=$?
run_compare qwen27 "$p27"; q27=$?
run_compare flashnext-explicit "$f1" "$f2" "$f3"; f_exp=$?
./recipe gguf "$f1" > results/flashnext-discovered.recipe.txt 2> results/flashnext-discovered.recipe.err; f_disc=$?
cmp -s results/flashnext-explicit.rust-ref.txt results/flashnext-discovered.recipe.txt; f_cmp=$?
printf 'flashnext-discovered recipe=%s cmp=%s lines=%s\n' "$f_disc" "$f_cmp" "$(wc -l < results/flashnext-discovered.recipe.txt)" | tee -a results/m02-acceptance.txt
run_compare alignment24 results/fixtures/tensor-align24.gguf; align24=$?
invalid_cli=0
for fixture in tensor-offset1 tensor-payload-truncated tensor-table-truncated tensor-invalid-align0 tensor-invalid-align7; do
	./recipe gguf "results/fixtures/$fixture.gguf" > "results/$fixture.cli.out" 2> "results/$fixture.cli.err"; rc=$?
	printf '%s cli_exit=%s expected=1\n' "$fixture" "$rc" | tee -a results/m02-acceptance.txt
	if [[ "$rc" != 1 ]]; then invalid_cli=1; fi
done
as --64 -o lookup-check.o lookup-check.s && ld -o lookup-check lookup-check.o build/gguf.o build/sys.o build/fmt.o && ./lookup-check > results/lookup-check.log 2>&1; lookup=$?
as --64 -o lookup-truncated-check.o lookup-truncated-check.s && ld -o lookup-truncated-check lookup-truncated-check.o build/gguf.o build/sys.o build/fmt.o && ./lookup-truncated-check > results/truncated-u32.log 2>&1; u32=$?
as --64 -o lookup-truncated-array-check.o lookup-truncated-array-check.s && ld -o lookup-truncated-array-check lookup-truncated-array-check.o build/gguf.o build/sys.o build/fmt.o && ./lookup-truncated-array-check > results/truncated-array.log 2>&1; array=$?
printf 'lookup=%s truncated_u32=%s truncated_array=%s\n' "$lookup" "$u32" "$array" | tee -a results/m02-acceptance.txt
rg -Fx -- '-22' results/truncated-u32.log >/dev/null; u32_value=$?
rg -Fx -- '-22' results/truncated-array.log >/dev/null; array_value=$?
rg -Fx 'file_size=1117320736' results/qwen25.recipe.err > results/file-size-proof.txt; size=$?
overall=$((samples || sample_count || fixtures || q25 || q27 || f_exp || f_disc || f_cmp || align24 || invalid_cli || lookup || u32 || array || u32_value || array_value || size))
printf 'overall=%s\n' "$overall" | tee -a results/m02-acceptance.txt
sha256sum src/gguf.s recipe check_tensor_data.rs gguf-types-reference.rs m02-signoff.sh results/tensor-address-readback.log results/tensor-malformed.log results/m02-acceptance.txt > results/proof.sha256
exit "$overall"
