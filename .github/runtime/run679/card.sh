#!/bin/bash
# Runs the programs of run679 on the NVIDIA card with kernels that were finished elsewhere. Usage, in the folder that holds them: card.sh [RUN...]
# clang answers questions about the machine and compiles nothing (ask-only.sh), and llc, rustc and cargo are hidden.
set -u
cd "$(dirname "$0")" && here=$PWD
real=$(realpath /usr/bin/clang); mkdir -p ask; hide=(--tmpfs /mnt --ro-bind "$real" /mnt/ask/clang --ro-bind "$here/ask-only.sh" "$real"); for tool in llc rustc cargo; do [ ! -e /usr/bin/$tool ] || hide+=(--ro-bind /dev/null "$(realpath /usr/bin/$tool)"); done
for run in ${*:-case indexer issue-indexed issue-dense long-indexed long-dense}; do
	values=(RATE_CASE=${run%-*}); arguments=(); program=rate
	case $run in indexer) program=suite; arguments=(--indexer) ;; case) program=issue; values=("ISSUE_OUT=$here/issue") ;; *-dense) values+=(RATE_KEEP=0) ;; esac
	mkdir -p "home/$run/.cache/recipe" "home/$run/work"; rm -rf "home/$run/.cache/recipe/native"; cp -r "cache/$run" "home/$run/.cache/recipe/native"
	free -g | awk '/^Mem/ { exit $7 < 7 }' || { echo "too little memory"; exit 1; }
	bwrap --dev-bind / / "${hide[@]}" env HOME="$here/home/$run" RECIPE_DEVICE=nv0 RECIPE_SUITE_ROOT="$here" RECIPE_SUITE_WORK="$here/home/$run/work" RECIPE_EVIDENCE="$here/home/$run/suite.json" "${values[@]}" \
		nice -n 19 timeout -k 5 110 "./$program" "${arguments[@]}" > "$run.card.log" 2>&1
	echo "$run exit $?"; tail -n 12 "$run.card.log" | cut -c1-300
done
