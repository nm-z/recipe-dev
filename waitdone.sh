#!/bin/bash
# waitdone.sh SUMMARY SCRIPTPAT TRIES
for i in $(seq 1 $3); do
	rg -q "^done" "$1" 2>/dev/null && break
	pgrep -f "$2" >/dev/null || { echo "script gone"; break; }
	sleep 10
done
cat "$1"
