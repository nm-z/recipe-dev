#!/bin/bash
# mtp4.sh DEVICE : 4-block Flash Next with the MTP head, draft counts 0-4, one load
cd /home/nate/codex/flashnext
dev=$1
s=$(date +%s)
flock --close nv25.lock env MODEL=/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf HEAD=/home/nate/mnt/sentry-models/unsloth/mtp-heads/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf PROBE_BLOCKS=4 PROBE_DRAFT_LAYER=48 BUDGET=48 DRAFTS=0,1,2,3,4 HOME=$PWD/fence/home-full timeout 900 fence/night-target/release/recipe run full-run.rs --cfg stored --device $dev > fence/mtp4-$dev.out 2> fence/mtp4-$dev.err
echo "mtp4 $dev exit=$? seconds=$(( $(date +%s) - s ))"
rg -o "split=.*|draft=\d+ (pp|tg)_tok_s.*|panicked.{0,300}" fence/mtp4-$dev.err
