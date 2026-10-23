#!/usr/bin/env bash
set -eu
cd /home/nate/codex/asm-port/recipe-exch/differential
proof="$PWD/comparator51"
mkdir -p "$proof/fixed" "$proof/recomputed"
cp -n compare.rs compare check_compare51.rs "$proof/fixed/"
printf 'case\tformat\told_exit\tnew_exit\n' > "$proof/recomputed.tsv"
for root in "$PWD"/suite/* "$PWD"/canonical/* "$PWD"/candidate39/f32-* "$PWD"/f32-general "$PWD"/f32-7x512 "$PWD"/f32-33x256 "$PWD"/*-general-trace; do
	if ! test -f "$root/recipe-output.bin" || ! test -f "$root/assembly-output.bin"; then continue; fi
	relative="${root#"$PWD/"}"
	name="${root##*/}"
	format="${name%%-*}"
	case "$format" in f32|q8|q4|q6|iq1|iq2|iq4) ;; *) continue ;; esac
	out="$proof/recomputed/${relative//\//_}"
	mkdir -p "$out"
	for file in comparison.log comparison.exit tested-sha256.txt; do
		if test -f "$root/$file"; then cp -n "$root/$file" "$out/original-$file"; fi
	done
	sha256sum "$root/shape.txt" "$root/recipe-output.bin" "$root/assembly-output.bin" > "$out/inputs-sha256.txt"
	code=0
	"$proof/fixed/compare" "$format" "$root" > "$out/comparison.log" 2> "$out/comparison.stderr" || code=$?
	printf '%s\n' "$code" > "$out/comparison.exit"
	old=NA
	if test -f "$root/comparison.exit"; then old="$(cat "$root/comparison.exit")"; fi
	printf '%s\t%s\t%s\t%s\n' "$relative" "$format" "$old" "$code" >> "$proof/recomputed.tsv"
done
for name in empty-q6 short-q6 invalid-format-1; do
	code=0
	format=q6
	if test "$name" = invalid-format-1; then format=unknown; fi
	"$proof/original/compare" "$format" "$proof/cases/$name" > "$proof/cases/$name/original-stdout.log" 2> "$proof/cases/$name/original-stderr.log" || code=$?
	printf '%s\n' "$code" > "$proof/cases/$name/original-exit.txt"
done
sha256sum recompare51.sh "$proof"/original/compare* "$proof"/fixed/* "$proof"/check_compare51 "$proof"/regression.* "$proof"/recomputed.tsv > "$proof/tested-sha256.txt"
fd --type f --hidden --no-ignore --print0 . "$proof/cases" "$proof/recomputed" | sort -z | xargs -0 sha256sum >> "$proof/tested-sha256.txt"
awk -F '\t' 'NR>1 {cases++; if ($3!="NA" && $3!=$4) changed++; if ($4==2) rejected++} END {printf "saved_cases=%d changed_exit_statuses=%d rejected_saved_cases=%d\n", cases, changed, rejected}' "$proof/recomputed.tsv"
