#!/bin/bash
cd /home/nate/codex/flashnext
export CUDA_DEVICE_ORDER=PCI_BUS_ID
for i in 6 7; do timeout 900 ./gpuprobe.bin $i > probes/probe-nv$i-20260930.jsonl 2> probes/probe-nv$i-20260930.err; done
for i in 2 3 5; do flock nv25.lock timeout 900 ./gpuprobe.bin $i > probes/probe-nv$i-20260930.jsonl 2> probes/probe-nv$i-20260930.err; done
echo done > probes/probe-all.done
