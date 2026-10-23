#!/bin/bash
cd /home/nate/codex/flashnext
echo "$(date +%H:%M:%S) waiting for nv1.lock and nv25.lock" >> fence/hold-for-jev.log
exec flock nv1.lock flock nv25.lock bash -c "echo \"\$(date +%H:%M:%S) holding nv1+nv25 locks for jev\" >> fence/hold-for-jev.log; sleep 43200"
