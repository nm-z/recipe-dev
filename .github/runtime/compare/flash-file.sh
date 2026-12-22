#!/bin/bash
# The first four blocks, the embeddings and the head of the public file, and the table rows that the fixed tokens address.
set -euo pipefail
df -h "$m"
name=Qwen3.8-Flash-Next-UD-Q4_K_XL
url=https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF/resolve/main/UD-Q4_K_XL/$name
bash "$given"/fetch.sh "$m"/$name-00001-of-00004.gguf $url-00001-of-00004.gguf 10946618 0-10946617
# qwen4exp.block_count, a u32 at byte 423, says 48 in the file
[ "$(od -An -tu4 -j 423 -N 4 "$m"/$name-00001-of-00004.gguf | tr -d ' ')" = 48 ]
printf '\004\000\000\000' | dd of="$m"/$name-00001-of-00004.gguf bs=1 seek=423 conv=notrunc status=none
bash "$given"/fetch.sh "$m"/$name-00002-of-00004.gguf $url-00002-of-00004.gguf 49720539552 0-8499047071
bash "$given"/fetch.sh "$m"/$name-00003-of-00004.gguf $url-00003-of-00004.gguf 32803030176 0-1048575
bash "$given"/fetch.sh "$m"/$name-00004-of-00004.gguf $url-00004-of-00004.gguf 28800138432 0-4095
n=0
while read -r offset; do
	dd if="$given"/rows.bin of="$m"/$name-00004-of-00004.gguf bs=90 skip=$n count=1 oflag=seek_bytes seek="$offset" conv=notrunc status=none
	n=$((n + 1))
done < "$given"/offsets
du -h "$m"/*
