#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/quant-order
make build/check-f32-order build/check-cuda build/check-qwen-decode >makefile-addition-check.log 2>&1
printf '0\n' >makefile-addition-check.exit
for format in q8 q4; do
 awk '/^native load /{sub(/^.* path=/, ""); sub(/ entrypoints=.*$/, ""); print}' "$format-trace/recipe.trace" | while IFS= read -r path; do cp "$path" "$format-trace/reference.cubin"; done
 sha256sum "$format-trace/recipe-output.bin" "$format-trace/original-reference-output.bin" >"$format-trace/reference-output-sha256.txt"
done
shopt -s globstar nullglob
for path in **/*; do
 [[ -f "$path" && "$path" != tested-sha256.txt && "$path" != manifest-check.log ]] || continue
 sha256sum "$path"
done >tested-sha256.txt
sha256sum -c tested-sha256.txt >manifest-check.log
cp -a /home/nate/codex/asm-port/recipe-lead/quant-order /home/nate/codex/asm-port/recipe-lead/quant-order-47aeb73d
sha256sum tested-sha256.txt src/ptx.s src/ptx_q4.s tests/check_contract_order.rs tests/check_matvec_bounds.rs tests/check_cuda.rs tests/cuda_identity.rs Makefile
wc -l tested-sha256.txt
