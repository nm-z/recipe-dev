#!/bin/bash
cd /mnt/models/flashnext-full
S=/data/archy-models/unsloth/Qwen3.8-Flash-Next-IQ1_S
for n in 00001 00003 00002; do
	f=Qwen3.8-Flash-Next-UD-IQ1_S-$n-of-00003.gguf
	start=$(date +%s)
	ssh -o BatchMode=yes sentry "cat $S/$f" > $f.part || { echo "$(date +%T) $f failed"; exit 1; }
	mv $f.part $f
	echo "$(date +%T) $f $(stat -c %s $f) bytes $(( $(stat -c %s $f) / ( $(date +%s) - start + 1 ) / 1000000 )) MB/s"
done
echo "$(date +%T) done"
