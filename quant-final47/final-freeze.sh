#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/quant-unroll47
shopt -s globstar nullglob
for path in **/*; do
 [[ -f "$path" && "$path" != tested-sha256.txt && "$path" != manifest-check.log ]] || continue
 sha256sum "$path"
done >tested-sha256.txt
sha256sum -c tested-sha256.txt >manifest-check.log
cp -a /home/nate/codex/asm-port/recipe-lead/quant-unroll47 /home/nate/codex/asm-port/recipe-lead/quant-final47
sha256sum tested-sha256.txt src/ptx.s src/ptx_q4.s src/qwen_step.s tests/check_contract_order.rs tests/check_matvec_bounds.rs tests/check_scalar_bounds.rs tests/check_cuda.rs Makefile
wc -l tested-sha256.txt
