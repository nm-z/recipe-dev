#!/bin/bash
# The step that is left of nm-z/recipe-dev#1141: the short projection on a gfx1101 card, 20 repeats traced and 20 untraced.
# This folder has to lie at /var/tmp/projection-1141. It starts no compiler: the kernels lie in home/, and cpu/clang and amd/clang are scripts that refuse.
# It writes only into this folder. Exit 0: the card agrees with the processor. 1: it does not. 2: nothing was started.
set -uo pipefail
here=/var/tmp/projection-1141
cd "$here" || exit 2
grep -qs '^gfx_target_version 110001$' "${KFD:-/sys/class/kfd/kfd/topology/nodes}"/*/properties || { echo "there is no gfx1101 card here"; exit 2; }
free=$(awk '/^MemAvailable/ { print int($2 / 1024) }' /proc/meminfo)
[ "$free" -ge 2048 ] || { echo "$free MB of memory are free, and 2048 are asked for"; exit 2; }
numbers() { grep -oE -- '-?[0-9]+\.[0-9]+(e-?[0-9]+)?'; }
status=0
for trace in 1 0; do
	name=$([ $trace = 1 ] && echo traced || echo untraced); mkdir -p "work/$name"
	HOME=$here/home RECIPE_DEVICE=amd0 RECIPE_TRACE=$trace RECIPE_TRACE_PATH=$here/$name.trace REPEAT=20 timeout -k 5 120 nice -n 19 ./projection "work/$name" > "$name.log" 2>&1
	code=$?
	grep '^run' "$name.log" | cut -d' ' -f3- | sort | uniq -c > "$name.lines"
	lines=$(awk '$1 == 20' "$name.lines" | wc -l)
	worst=$(paste <(cut -c9- "$name.lines" | numbers) <(cut -c9- expected.lines | numbers) | awk 'NF != 2 { print "no match"; exit } { d = $1 - $2; if (d < 0) d = -d; if (d > w) w = d } END { if (NF == 2) printf "%.9f\n", w }')
	if [ $code = 0 ] && [ "$lines" = 2 ] && [ "$(wc -l < "$name.lines")" = 2 ] && awk -v w="$worst" 'BEGIN { exit !(w ~ /^[0-9.]+$/ && w <= 1e-6) }'; then verdict=PASS; else verdict=FAIL; status=1; fi
	echo "$verdict $name exit=$code equal_lines=$lines of 2 worst_difference=$worst"
	[ $verdict = PASS ] || { head -6 "$name.lines"; grep -v '^run' "$name.log" | tail -4; }
done
exit $status
