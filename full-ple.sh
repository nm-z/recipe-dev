#!/bin/bash
# full.sh TAG BINARY DEVICES DRAFTS
cd /home/nate/codex/flashnext
tag=$1; bin=$2; dev=$3; drafts=$4
s=$(date +%s)
flock --close nv1.lock flock --close nv25.lock env PREFETCH=/home/nate/mnt/sentry-models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00002-of-00003.gguf:364000000:29165000000 MODEL=/home/nate/mnt/sentry-models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf HEAD=/home/nate/mnt/sentry-models/unsloth/mtp-heads/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf BUDGET=48 DRAFTS=$drafts HOME=$PWD/fence/home-full timeout 2400 $bin run full-run-ple.rs --cfg stored --device $dev > fence/full-$tag.out 2> fence/full-$tag.err
echo "$tag exit=$? seconds=$(( $(date +%s) - s )) dev=$dev"
rg -o "split=.*|draft=\d+ (pp|tg)_tok_s.*|panicked.{0,300}|error.{0,300}" fence/full-$tag.err
ref=$(rg -o "ids=\[.*\]" t-probe-target-f32-0.err | head -1)
for d in $(echo $drafts | tr , " "); do
	got=$(rg -o "draft=$d ids=\[.*\]" fence/full-$tag.err | sed "s/draft=$d //")
	[ "$got" = "$ref" ] && echo "draft=$d ids match Sep 27 reference (48)" || echo "draft=$d ids DIFFER from Sep 27 reference"
done
