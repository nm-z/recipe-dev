#!/bin/bash
# Waits for 00:30:20 and for nv1-nv3, nv5-nv7 to hold under 500 MiB (jev's copies paused), then the full-model baseline.
cd /home/nate/codex/flashnext
now=$(date +%s); at=$(date -d "tomorrow 00:30:20" +%s); [ $at -gt $now ] && sleep $((at - now))
deadline=$(( $(date +%s) + 900 ))
until [ "$(nvidia-smi --query-gpu=index,memory.used --format=csv,noheader,nounits | awk -F", " '$1!=0 && $1!=4 && $2>500' | wc -l)" = 0 ]; do
	[ $(date +%s) -gt $deadline ] && { echo "$(date +%T) dies still busy, not started" >> fence/window.log; exit 1; }
	sleep 10
done
echo "$(date +%T) dies free, starting full-model baseline" >> fence/window.log
mountpoint -q /home/nate/mnt/sentry-models || { echo "$(date +%T) sshfs mount gone" >> fence/window.log; exit 1; }
fence/full.sh base fence/night-target/release/recipe nv1.nv2.nv3.nv5.nv6.nv7 0,3 >> fence/window.log 2>&1
echo "$(date +%T) baseline finished" >> fence/window.log
