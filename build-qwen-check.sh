#!/usr/bin/env bash
set -euo pipefail
cd /home/nate/codex/asm-port/recipe-lead/integration
name=${1:?check name}
objects=(qwen_model qwen_weights weights qwen gguf sys fmt heap ptx ptx_q4 ptx_q6 ptx_transformer ptx_attention cuda cuda_runtime)
if [[ $name == decode ]]; then objects+=(qwen_step rope); fi
link=()
for object in "${objects[@]}"; do
  as --64 -o "build/$object.o" "src/$object.s"
  link+=(-C "link-arg=build/$object.o")
done
rustc --edition 2024 -O "tests/check_qwen_$name.rs" "${link[@]}" -C relocation-model=static -o "build/check-qwen-$name"
