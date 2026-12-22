#!/usr/bin/env bash
# Run branch of issue 1064, never merged: builds rnj-1.rs as a program and its CPU kernels for one Broadwell
# machine, so that the machine itself compiles nothing, and times it here natively too.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$PWD/evidence"
mkdir -p "$out" work /kept
lscpu > "$out/machine.txt"
model="$PWD/work/model.gguf"
curl -fsSL -o "$model" https://huggingface.co/lmstudio-community/rnj-1-instruct-GGUF/resolve/main/rnj-1-instruct-Q4_K_M.gguf &
rustc --edition=2024 rnj-1.rs --extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps -o "$out/rnj-1-new"
wait
mv /usr/bin/clang /usr/bin/clang-kept
cat > /usr/bin/clang <<WRAP
#!/bin/bash
if [[ -n "\${FOR_BROADWELL:-}" ]]; then
	case " \$* " in
		*" --version "*) cat $here/version.txt; exit 0 ;;
		*" -### "*) cat $here/query.txt >&2; exit 0 ;;
	esac
fi
last="\${@: -1}"
[[ "\$last" == */native/*.ll ]] && cp "\$last" "/kept/\${KEEP:-kernel}.ll"
exec -a /usr/bin/clang /usr/bin/clang-kept "\$@"
WRAP
chmod +x /usr/bin/clang
export RECIPE_INPUT="$model" RECIPE_FORCE_CPU=1 RECIPE_DEVICE=cpu RECIPE_CONTEXT=64 RECIPE_MESSAGE=Hi
request() { # name, more environment
	local name="$1"; shift
	env KEEP="$name" "$@" "$out/rnj-1-new" > "$out/$name.log" 2>&1; echo "exit $?" >> "$out/$name.log"
	grep "^exit\|tok/s\|panicked" -A1 "$out/$name.log" | cut -c1-200
}
request new FOR_BROADWELL=1
cp -r ~/.cache/recipe/native "$out/native"
request native A=1
request new-again FOR_BROADWELL=1
request native-again A=1
clang-kept -x ir -O2 -march=native -fPIC -S -o "$out/native.s" /kept/native.ll 2> "$out/assembly.log"
mv /usr/bin/clang-kept /usr/bin/clang
xz -T0 -6 "$out/native.s"
rm -f "$model"
