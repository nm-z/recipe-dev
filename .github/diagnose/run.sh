#!/bin/bash
# rnj-1 on a gfx1101 card, one prompt: part of nm-z/recipe-dev#1044, with the program and the kernels of 516da024.
# Usage: ./run.sh MODEL.gguf. This folder has to lie at /var/tmp/rnj-1-card. It starts no compiler: the kernels lie in
# home/, and cpu/clang and amd/clang are scripts that refuse. It writes only into this folder, 1 GB at most.
# Exit 0: the reply names Paris. 1: it does not, or the program failed. 2: nothing was started.
set -uo pipefail
here=/var/tmp/rnj-1-card
model=${1:?the path of rnj-1-instruct-Q4_K_M.gguf}
cd "$here" || exit 2
[ "$(stat -Lc %s "$model" 2> /dev/null)" = "$(cat model.bytes)" ] || { echo "$model has not the size of the file the kernels are for"; exit 2; }
grep -qs '^gfx_target_version 110001$' "${KFD:-/sys/class/kfd/kfd/topology/nodes}"/*/properties || { echo "there is no gfx1101 card here"; exit 2; }
free=0
for total in "${DRM:-/sys/class/drm}"/card*/device/mem_info_vram_total; do
	[ -r "$total" ] || continue
	now=$(($(cat "$total") - $(cat "${total%total}used")))
	[ $now -le $free ] || free=$now
done
[ $free -ge $((7 << 30)) ] || { echo "$((free >> 20)) MB of card memory are free, and 7168 are asked for"; exit 2; }
memory=$(awk '/^MemAvailable/ { print int($2 / 1024) }' /proc/meminfo)
[ "$memory" -ge 8192 ] || { echo "$memory MB of memory are free, and 8192 are asked for"; exit 2; }
[ -n "${DRY:-}" ] || export RECIPE_REFERENCE_WRITE=$here/card.ref
ulimit -f 1048576
HOME=$here/home RECIPE_INPUT=$model RECIPE_DEVICE=amd0 RECIPE_CONTEXT=4096 RECIPE_MESSAGE="What is the capital of France?" RECIPE_TRACE=0 \
	timeout -k 5 "${LIMIT:-60}" nice -n 19 ./rnj-1 > card.log 2>&1
code=$?
grep -v '^node \|^gap ' card.log | cut -c1-400 | tail -n 12
if [ $code = 0 ] && grep -q 'Paris' card.log; then echo "PASS exit=$code"; exit 0; fi
echo "FAIL exit=$code"
exit 1
