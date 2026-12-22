#!/bin/bash
# Run branch of issue #1044, never merged: train Gemma 3 270M from its file, and write down the memory while it runs.
set -uo pipefail
free -m
(while sleep 10; do echo "memory $(date -u '+%H:%M:%S') $(awk '/^MemAvailable|^SwapFree/ { printf "%s %d MB ", $1, $2 / 1024 }' /proc/meminfo) $(ps -eo rss,comm --sort=-rss | awk 'NR == 2 { printf "largest %s %d MB", $2, $1 / 1024 }')"; done) &
CORPUS_CHECK=train bash "$(dirname "$0")/corpus.sh" gemma-3-270m-q8
status=$?
kill %1
exit $status
