#!/bin/bash
# Kill the given pid when MemAvailable falls under 3 GiB; log the low-water mark.
low=999999999
while kill -0 $1 2>/dev/null; do
	a=$(awk "/MemAvailable/{print \$2}" /proc/meminfo)
	[ $a -lt $low ] && low=$a && echo "low $((low/1024)) MiB" > /home/nate/codex/flashnext/memguard.log
	[ $a -lt 3145728 ] && { echo "killed at $((a/1024)) MiB" >> /home/nate/codex/flashnext/memguard.log; kill -9 $1; }
	sleep 1
done
