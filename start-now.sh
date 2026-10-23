#!/bin/bash
cd /home/nate/codex/flashnext
busy=$(nvidia-smi --query-gpu=index,memory.used --format=csv,noheader,nounits | awk -F", " '$1!=0 && $1!=4 && $2>500' | wc -l)
[ "$busy" = 0 ] || { echo "$(date +%T) $busy dies still busy, not started" >> fence/window.log; exit 1; }
mountpoint -q /home/nate/mnt/sentry-models || { echo "$(date +%T) sshfs mount gone" >> fence/window.log; exit 1; }
kill -- -$(cat fence/hold-for-jev.pid)
echo "$(date +%T) dies free, locks released, starting full-model baseline" >> fence/window.log
fence/full.sh base fence/night-target/release/recipe nv1.nv2.nv3.nv5.nv6.nv7 0,3 >> fence/window.log 2>&1
echo "$(date +%T) baseline finished" >> fence/window.log
