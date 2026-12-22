#!/bin/bash
# Run branch of issue #1092, never merged: builds the corpus program with the AMD backend, once for murky and once for each part.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$PWD
pacman -S --noconfirm --needed rocm-llvm rocm-device-libs hsa-rocr patch 2>&1 | tail -n 2
work=$(mktemp -d)
mkdir -p "$root/evidence/programs"
build() { # NAME [PATCH]
	local tree=$work/$1
	mkdir -p "$tree/data"
	tar -cf - --exclude=./target --exclude=./data --exclude=./evidence . | tar -xf - -C "$tree"
	cd "$tree" || return 1
	if [ -n "${2:-}" ]; then patch -p1 --no-backup-if-mismatch < "$here/patches/$2.diff" || return 1; fi
	cargo build --release --lib --bin recipe 2>&1 | tail -n 1
	grep -l 'cfg=amd' target/release/build/recipe-*/output | head -n 1
	rustc --edition=2024 -C strip=symbols "$here/corpus.rs" --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$root/evidence/programs/corpus-$1" || return 1
	gzip -9 "$root/evidence/programs/corpus-$1"
	cd "$root" || return 1
}
for name in murky:"" delta:delta-walk blocks:shared-blocks unroll:normalize-unroll; do
	build "${name%%:*}" "${name#*:}" > "$work/${name%%:*}.log" 2>&1 &
done
wait
for name in murky delta blocks unroll; do echo "== $name"; cat "$work/$name.log"; done
ls -l "$root/evidence/programs"
