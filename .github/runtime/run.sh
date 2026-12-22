#!/usr/bin/env bash
# Run branch of issue 1064, never merged: rnj-1 on the CPU with the default branch and with each step of the
# change, natively and with code for a Broadwell. The kernel sources come back in evidence/.
set -uo pipefail
out="$PWD/evidence"
mkdir -p "$out" work
{ lscpu; free -m; df -h .; } > "$out/machine.txt"
model="$PWD/work/model.gguf"
curl -fsSL -o "$model" https://huggingface.co/lmstudio-community/rnj-1-instruct-GGUF/resolve/main/rnj-1-instruct-Q4_K_M.gguf &
declare -A commits=([base]=516da024 [window]=5779205 [decode]=1e58ca2)
declare -A roots=([barrier]="$PWD")
for name in "${!commits[@]}"; do
	roots[$name]="/build/$name"
	mkdir -p "/build/$name"
	(curl -fsSL "https://github.com/nm-z/recipe-dev/archive/${commits[$name]}.tar.gz" | tar -xz -C "/build/$name" --strip-components=1
	cd "/build/$name" && cargo build --release --lib --bin recipe > "$out/build-$name.log" 2>&1 || echo "build of $name failed") &
done
wait
mv /usr/bin/clang /usr/bin/clang-kept
mkdir -p /kept
cat > /usr/bin/clang <<'WRAP'
#!/bin/bash
last="${@: -1}"
if [[ "$last" == *.ll && "$last" == */native/* ]]; then
	name="$(basename "$last")"
	cp "$last" "/kept/$KEEP.ll"
	printf '%s\n' "$*" > "/kept/$KEEP.command"
fi
arguments=()
for argument in "$@"; do
	if [[ "$argument" == -march=native && -n "${AS_CPU:-}" ]]; then
		arguments+=("-march=$AS_CPU" -mavx2 -mfma -mf16c -mbmi -mbmi2)
	else
		arguments+=("$argument")
	fi
done
exec -a /usr/bin/clang /usr/bin/clang-kept "${arguments[@]}"
WRAP
chmod +x /usr/bin/clang
export RECIPE_INPUT="$model" RECIPE_FORCE_CPU=1
run() { # step, CPU to compile for, more environment
	local step="$1" cpu="$2" name="$1-${2:-native}"; shift 2
	(cd "${roots[$step]}" && env KEEP="$name" AS_CPU="$cpu" "$@" ./target/release/recipe run rnj-1.rs --device cpu --ctx 64 -p Hi > "$out/$name.log" 2>&1; echo "exit $?" >> "$out/$name.log")
	echo "== $name"; grep -h "^exit\|tok/s\|^reference\|panicked" -A1 "$out/$name.log" | cut -c1-300 | tail -8
}
run base "" RECIPE_REFERENCE_WRITE=/reference
run window "" A=1
run decode "" A=1
run barrier "" RECIPE_REFERENCE=/reference
run base broadwell A=1
run barrier broadwell A=1
run decode broadwell A=1
cat ~/.cache/recipe/cpu-peaks > "$out/peaks.txt"
for name in base-broadwell barrier-broadwell barrier-native; do
	target=(-march=broadwell); [[ "$name" == *native ]] && target=(-march=native)
	level="$(grep -o -- ' -O[0-9a-z]*' "/kept/$name.command" | head -1)"
	clang-kept -x ir $level "${target[@]}" -fPIC -S -o "$out/$name.s" "/kept/$name.ll" 2>> "$out/assembly.log"
	cp "/kept/$name.ll" "$out/"
done
mv /usr/bin/clang-kept /usr/bin/clang
xz -T0 -6 "$out"/*.s "$out"/*.ll
rm -f "$model"
