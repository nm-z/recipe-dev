#!/bin/bash
# Hooks the recipe session when a GPU running a recipe process from ~/codex/flashnext is above 90 C, at most every 10 min.
stamp=/home/nate/codex/flashnext/gpuheat.last
[ -f "$stamp" ] && [ $(( $(date +%s) - $(stat -c %Y "$stamp") )) -lt 600 ] && exit 0
declare -A temp name
while IFS=", " read -r uuid index t; do temp[$uuid]=$t; name[$uuid]=nv$index; done < <(nvidia-smi --query-gpu=uuid,index,temperature.gpu --format=csv,noheader)
hot=""
while IFS=", " read -r pid uuid; do
	cmd=$(tr "\0" " " < /proc/$pid/cmdline 2>/dev/null)
	[[ "$cmd" == /home/nate/codex/flashnext/*recipe-script* ]] || continue
	[ "${temp[$uuid]:-0}" -gt 90 ] && hot="$hot ${name[$uuid]}=${temp[$uuid]}C(pid $pid)"
done < <(nvidia-smi --query-compute-apps=pid,gpu_uuid --format=csv,noheader)
[ -n "$hot" ] && touch "$stamp" && dsh hook --deliver 39358c64-59c0-4765-9ea1-4a926d640378 "archy gpuheat: recipe GPU above 90 C:$hot"
exit 0
