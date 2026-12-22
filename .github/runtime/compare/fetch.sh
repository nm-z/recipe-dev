#!/bin/bash
# fetch.sh FILE URL SIZE FIRST-LAST...: a file of SIZE bytes that holds these byte ranges and is empty elsewhere
set -euo pipefail
file=$1 url=$2; truncate -s "$3" "$file"; shift 3
piece=268435456
for range in "$@"; do
	first=${range%-*} last=${range#*-}
	for (( at = first; at <= last; at += piece )); do echo "$at $(( at + piece - 1 < last ? at + piece - 1 : last ))"; done
done | xargs -P 8 -L 1 bash -c 'curl -sfL --retry 5 --retry-all-errors -r "$2-$3" "$1" | dd of="$0" bs=1M iflag=fullblock oflag=seek_bytes seek="$2" conv=notrunc status=none; test "${PIPESTATUS[*]}" = "0 0"' "$file" "$url"
