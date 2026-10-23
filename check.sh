#!/usr/bin/env bash
S=/home/nate/claude/transport-scratch
cd /home/nate/work/fl-derive-transport && CARGO_TARGET_DIR=$PWD/target cargo build --release --color never > $S/build4.log 2>&1; echo "BUILD_EXIT=$?"
cd $S/probe && CARGO_TARGET_DIR=$S/probe-target cargo build --release --color never > $S/probe-build4.log 2>&1; echo "PROBE_BUILD_EXIT=$?"
rm -f $S/worker.ptx
$S/probe-target/release/transport-probe && echo "PROBE_EXIT=0" || echo "PROBE_EXIT=$?"
cd $S && /opt/cuda-11.4/bin/ptxas -c -arch=sm_52 -O1 -o worker.cubin worker.ptx > worker-ptxas.log 2>&1; echo "PTXAS_EXIT=$?"
perl /home/nate/claude/ptxmatch/ptxmatch.pl /home/nate/work/derive-ref/ptx/transport.ptx worker.ptx split_send split_local_combine split_return split_combine; echo "MATCHER_EXIT=$?"
