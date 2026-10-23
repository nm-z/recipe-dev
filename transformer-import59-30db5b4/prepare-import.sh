#!/bin/bash
set -eu
cd /home/nate/codex/asm-port/recipe-lead/transformer-import59-30db5b4
frozen=/home/nate/codex/asm-port/recipe-predict/differential/frozen-7dcd7b49993a-3bc055f1bb7f
for name in ptx_attention ptx_transformer rope; do cp "$frozen/src/$name.s" "src/$name.s"; done
for name in qwen_model qwen_step; do cp "/home/nate/codex/asm-port/recipe-lead/transformer-integration49-0daa605/src/$name.s" "src/$name.s"; done
cp "$frozen/private-tests/check_attention.rs" tests/check_attention.rs
cp "$frozen/private-tests/check_transformer.rs" tests/check_transformer.rs
cp "$frozen/check_rope_table.rs" tests/check_rope_table.rs
cp /home/nate/codex/asm-port/recipe-lead/transformer-portable59/{check_transformer_recipe.rs,transformer_fixture.rs} tests/
cp /home/nate/codex/asm-port/recipe-lead/attention49-v2/tests/check_step.rs tests/check_qwen_step.rs
cp /home/nate/codex/asm-port/recipe-lead/attention49-v2/tests/check_score_bytes.rs tests/check_qwen_score_bytes.rs
mkdir -p tests/fixtures/transformer/fixtures tests/fixtures/transformer/original-src
cp "$frozen/fixtures/cases.txt" tests/fixtures/transformer/fixtures/cases.txt
cp "$frozen/original-src/transformer.ptx" tests/fixtures/transformer/original-src/transformer.ptx
while IFS= read -r id; do
  destination=tests/fixtures/transformer/fixtures/$id
  mkdir -p "$destination"
  for file in shape.txt input.bin recipe-output.bin recipe-trace.log; do cp "$frozen/fixtures/$id/$file" "$destination/$file"; done
  for file in a.bin b.bin; do if test -f "$frozen/fixtures/$id/$file"; then cp "$frozen/fixtures/$id/$file" "$destination/$file"; fi; done
done < "$frozen/fixtures/cases.txt"
