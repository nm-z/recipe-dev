#!/bin/bash
for i in $(seq 3 40); do eval "exec $i>&-"; done
cd /home/nate/codex/flashnext
export PATH=/data/toolchains/rust-arch-1.98.0:$PATH
MODEL=/home/nate/models/qwen27b/Qwen3.8-27B-UD-IQ2_XXS.gguf ADDRESS=0.0.0.0:18480 POSITIONS=2048 HOME=$PWD/serve27 setsid nohup split/release/recipe run serve27b.rs --cfg stored --device nv0.nv4 > serve27/server.out 2> serve27/server.err < /dev/null &
echo $! > serve27/server.pid
echo started $(cat serve27/server.pid)
