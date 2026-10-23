#!/bin/bash
P=$(cat /home/nate/codex/flashnext/serve27/server.pid 2>/dev/null)
[ -n "$P" ] && kill -- -$P 2>/dev/null
for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -f "[s]erve27b.rs" >/dev/null || break; sleep 1; done
for q in $(pgrep -f "[s]erve27b.rs"); do kill $q; done
echo stopped
