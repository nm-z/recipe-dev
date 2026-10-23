#!/usr/bin/env bash
set -uo pipefail
cd /home/nate/codex/asm-port/recipe-fuse/differential
reference=/home/nate/codex/flashnext/fence/night-target/release/recipe
templates=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out
if test "${1:-}" = pair; then
	root=$2
	format=$3
	printf 'HOME=%s\nreference_mask=unset\nreference_device=nv4\nassembly_mask=4\nexpected_UUID=906e6ede6cded0dd5110d1bb8bf2458d\n' "$HOME" > "$root/invocation.txt"
	fd --hidden --type f --max-depth 2 . "$HOME/.cache/recipe/native" > "$root/cache-before-files.txt" 2> "$root/cache-before.stderr"
	nvidia-smi -i GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d --query-gpu=uuid,pci.bus_id,name --format=csv,noheader > "$root/device.txt" 2> "$root/device.stderr"
	sha256sum "$root/weights.bin" "$root/weights.gguf" "$root/input.bin" "$root/shape.txt" > "$root/inputs-before.sha256"
	printf 'lane_tuning=1\nlane_window=16\nlane_temperature=0.03\nlane_candidates=0,1,2,4,8,16\nchosen_lane_team=not_exposed_by_archive_trace\n' > "$root/tuner-state.txt"
	env -u CUDA_VISIBLE_DEVICES -u RECIPE_REFERENCE -u RECIPE_REFERENCE_WRITE FIXTURE_ROOT="$root" CUDA_DEVICE_ORDER=PCI_BUS_ID RECIPE_TRACE=1 RECIPE_TRACE_NODES=0..0 RECIPE_TRACE_PATH="$root/recipe.trace" RECIPE_TEMPLATE_ROOT="$templates" timeout --kill-after=5s 180 "$reference" run recipe_reference.rs --cfg stored --device nv4 > "$root/recipe.stdout" 2> "$root/recipe.stderr"
	rc=$?
	printf '%s\n' "$rc" > "$root/recipe.exit"
	artifact=$(awk '/native artifact key=/{sub(/^.*path=/,"");print;exit}' "$root/recipe.trace" 2>/dev/null)
	ir=$(awk '/native source key=/{sub(/^.*path=/,"");print;exit}' "$root/recipe.trace" 2>/dev/null)
	if test -n "$artifact" && test -f "$artifact"; then
		cp "$artifact" "$root/reference.cubin"
		directory=${artifact%/*}
		shopt -s nullglob
		for path in "$directory"/schedule-*.tsv; do cp "$path" "$root/${path##*/}"; done
		fd --hidden --type f --max-depth 1 . "$directory" > "$root/cache-after-files.txt"
	fi
	if test -n "$ir" && test -f "$ir"; then cp "$ir" "$root/reference.ll"; fi
	if test -f "$root/recipe.trace"; then rg 'native artifact|native source|native schedule|schedule (budget|cache|tune|select)|precision node|clocks window' "$root/recipe.trace" > "$root/cache-schedule.txt"; fi
	if test "$rc" -eq 0; then
		env CUDA_VISIBLE_DEVICES=4 CUDA_DEVICE_ORDER=PCI_BUS_ID timeout --kill-after=5s 120 ./asm_matvec "$format" "$root" > "$root/assembly.stdout" 2> "$root/assembly.stderr"
		ac=$?
		printf '%s\n' "$ac" > "$root/assembly.exit"
		if test "$ac" -eq 0; then ./compare "$format" "$root" > "$root/comparison.log" 2>&1; printf '%s\n' "$?" > "$root/comparison.exit"; fi
	fi
	sha256sum --check "$root/inputs-before.sha256" > "$root/inputs-after.check"
	sha256sum "$reference" /home/nate/codex/flashnext/fence/night-target/release/librecipe.rlib recipe_reference.rs asm_matvec.rs asm_matvec compare.rs compare assembly-src/src/ptx*.s assembly-src/src/cuda*.s assembly-src/build/*.o "$root"/* > "$root/tested.sha256" 2> "$root/hash.stderr"
	touch "$root/pair.done"
	exit 0
fi
for case in q5-dyadic q5-general q5-real q3-dyadic q3-general q3-real f16-dyadic f16-general f16-subnormal bf16-dyadic bf16-general bf16-subnormal bf16-real; do
	root="$PWD/cases/$case"
	if test -e "$root/pair.done"; then continue; fi
	format=${case%%-*}
	flock -x /home/nate/codex/asm-port/nv4.lock bash "$PWD/run_pairs.sh" pair "$root" "$format"
	rc=$(cat "$root/recipe.exit")
	ac=NA
	cc=NA
	if test -f "$root/assembly.exit"; then ac=$(cat "$root/assembly.exit"); fi
	if test -f "$root/comparison.exit"; then cc=$(cat "$root/comparison.exit"); fi
	printf 'case=%s reference_exit=%s assembly_exit=%s comparison_exit=%s\n' "$case" "$rc" "$ac" "$cc"
	if test -f "$root/comparison.log"; then tail -1 "$root/comparison.log"; else tail -c 900 "$root/recipe.stderr"; fi
	if test "$rc" != 0 || test "$ac" != 0 || test "$cc" != 0; then exit 3; fi
done
