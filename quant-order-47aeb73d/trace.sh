#!/bin/bash
set -eu
base=/home/nate/codex/asm-port/recipe-lead/quant-order
reference=/home/nate/codex/flashnext/fence/night-target/release/recipe
source=/home/nate/codex/asm-port/recipe-exch/differential
mkdir -p "$base"
cp "$source/recipe_reference.rs" "$base/recipe_reference.rs"
cd "$base"
for format in q8 q4; do
  root=$base/$format-trace
  mkdir -p "$root"
  cp "$source/suite/$format-general/"{weights.gguf,weights.bin,input.bin,shape.txt} "$root/"
  cp "$source/suite/$format-general/recipe-output.bin" "$root/original-reference-output.bin"
  export FIXTURE_ROOT="$root" RECIPE_TRACE=1 RECIPE_TRACE_PATH="$root/recipe.trace" CUDA_DEVICE_ORDER=PCI_BUS_ID
  export RECIPE_TEMPLATE_ROOT=/home/nate/codex/flashnext/fence/night-target/release/build/recipe-d21c7d6c08a2569b/out
  unset CUDA_VISIBLE_DEVICES
  if flock -x /home/nate/codex/asm-port/nv4.lock timeout --kill-after=5s 180 "$reference" run recipe_reference.rs --cfg stored --device nv4 >"$root/recipe.stdout" 2>"$root/recipe.stderr"; then result=0; else result=$?; fi
  printf '%s\n' "$result" >"$root/recipe.exit"
  [ "$result" -eq 0 ] || exit "$result"
  if cmp "$root/original-reference-output.bin" "$root/recipe-output.bin"; then result=0; else result=$?; fi
  printf '%s\n' "$result" >"$root/original-comparison.exit"
  awk '/^native source /{sub(/^.* path=/, ""); print}' "$root/recipe.trace" | while IFS= read -r path; do cp "$path" "$root/reference.ll"; done
  printf 'format=%s exit=0 original_cmp=%s\n' "$format" "$result"
done
