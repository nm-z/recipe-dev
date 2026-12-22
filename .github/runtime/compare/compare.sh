#!/bin/bash
# compare.sh BASE: builds BASE beside the commit in the current folder and decodes the same tokens with both on the
# processor. Keeps the generated modules, counts their loops and grid barriers, and compares winners and logits.
set -uo pipefail
missing=0 base=$1 change=$PWD given=$(cd "$(dirname "$0")" && pwd)
out=$PWD/evidence m=/compare/m
export given m
mkdir -p "$out" "$m" /compare/logits
say() { echo "$(date +%T) $*" | tee -a "$out/compare.txt"; }
say "$(nproc) processors, $(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1), $(free -g | awk '/^Mem/ {print $2}') GB"
df -h /compare

# Recipe compiles each generated module with clang and deletes it. This keeps a copy where KEEP names a folder.
real=$(readlink -f /usr/bin/clang)
mv "$real" "$real.real"
printf '#!/bin/bash\nif [ -n "${KEEP:-}" ]; then for word in "$@"; do case $word in *.ll) cp "$word" "$KEEP/module$(basename "$word")";; esac; done; fi\nexec "%s.real" "$@"\n' "$real" > "$real"
chmod +x "$real"

# The downloads, the base and the AMD and NVIDIA templates of the change, which build.rs writes where it finds their tools.
bash "$given/fetch.sh" "$m/qwen25.gguf" https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf 1117320736 0-1117320735 > "$out/qwen-file.log" 2>&1 & qwen_file=$!
bash "$given/flash-file.sh" > "$out/flash-file.log" 2>&1 & flash_file=$!
build_base() {
	git init -q /compare/base && cd /compare/base && git sparse-checkout set --no-cone '/*' '!/data/' \
		&& git fetch -q --depth 1 --filter=blob:none https://github.com/nm-z/recipe-dev.git "$base" && git checkout -q FETCH_HEAD && cargo build --release --lib --bin recipe
}
build_base > "$out/base-build.log" 2>&1 & base_build=$!
wait $base_build; say "base build ended with $?"
wait $qwen_file; say "qwen file ended with $?"
wait $flash_file; say "flash file ended with $?"

# Each version is installed as the README says, the program and its library together, and starts as `recipe run`.
install_version() {	# install_version VERSION FOLDER
	install -D -m 755 "$2/target/release/recipe" "/opt/recipe-$1/recipe" && install -D -m 644 "$2/target/release/librecipe.rlib" "/opt/recipe-$1/librecipe.rlib" || return 1
	mkdir -p /compare/$1.scripts && sed -e '/^fn main/,$d' -e '/^use recipe::infer/d' "$2/qwen4exp.rs" | cat - "$given/drive.rs" > /compare/$1.scripts/flash.rs
	cat "$given/qwen25.head.rs" "$given/drive.rs" > /compare/$1.scripts/qwen25.rs
	(cd / && sha256sum opt/recipe-$1/recipe opt/recipe-$1/librecipe.rlib)
}
install_version base /compare/base > "$out/base-programs.log" 2>&1; say "base installed with $?"
install_version change "$change" > "$out/change-programs.log" 2>&1; say "change installed with $?"
tail -n 30 "$out"/*-programs.log

export RECIPE_FORCE_CPU=1 RECIPE_CPU_PEAK_GFLOPS=50 RECIPE_CPU_PEAK_GBPS=20
decode() {	# decode NAME VERSION, with GGUF, IDS, PROMPT and STEPS set
	export HOME=/compare/$2.home KEEP=/compare/$2.keep/$1 LOGITS=/compare/logits/$1.$2
	mkdir -p "$HOME" "$KEEP"
	faults=$(awk '/^pgmajfault/ {print $2}' /proc/vmstat)
	timeout 600 "/opt/recipe-$2/recipe" run "/compare/$2.scripts/$1.rs" --device cpu > "$out/$1.$2.txt" 2> "$out/$1.$2.err"
	say "$1 $2 ended with $?"
	tail -n 3 "$out/$1.$2.err"
	say "$1 $2 major page faults $(( $(awk '/^pgmajfault/ {print $2}' /proc/vmstat) - faults ))"
	cat "$out/$1.$2.txt" >> "$out/compare.txt"
}
compare() {	# compare NAME
	local version module
	for version in base change; do
		decode "$1" $version
		module=$(ls -S /compare/$version.keep/$1/*.ll 2>/dev/null | head -1)
		[ -n "$module" ] || continue
		say "$1 $version module: $(gawk -f "$given/count.awk" "$module")"
		gzip -c "$module" > "$out/$1.$version.ll.gz"
	done
	if [ ! -s /compare/logits/$1.base ] || [ ! -s /compare/logits/$1.change ]; then say "$1 HAS NO RESULT"; missing=1; return; fi
	if cmp /compare/logits/$1.base /compare/logits/$1.change; then say "$1 logits identical in all $(stat -c %s /compare/logits/$1.base) bytes"; else say "$1 logits differ"; fi
	if [ "$(grep winners "$out/$1.base.txt" || echo none)" = "$(grep winners "$out/$1.change.txt")" ]; then say "$1 winners identical"; else say "$1 winners differ"; fi
	# once more under a trace that reuses the slots as a plain run does: the barriers that one token passes
	for version in base change; do
		TRACED=1 RECIPE_TRACE_REUSE=1 RECIPE_TRACE_PATH=/compare/$1.$version.trace decode "$1" $version > /dev/null
		say "$1 $version traced: $(grep -m1 -E 'nodes fused|layout grid barriers' /compare/$1.$version.trace)"
		say "$1 $version last window: $(grep '^barriers window' /compare/$1.$version.trace | tail -1 | sed 's/^\(barriers window [^ ]* [^ ]*\).* \(total:.*\)$/\1 \2/')"
		grep -E '^(layout|barriers window|clocks window)' /compare/$1.$version.trace | gzip -c > "$out/$1.$version.trace.gz"
	done
}
GGUF=$m/qwen25.gguf IDS=785,6722,315,9625,374 PROMPT=5 STEPS=32
export GGUF IDS PROMPT STEPS
compare qwen25
GGUF=$m/Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf
IDS=760,6511,314,9338,369,11751,11,321,279,6511,314,14898,369,21047,13,561,7526,3177,303,279,1814,539,6823,369 PROMPT=5 STEPS=20
compare flash
for turn in 1 2 3; do for version in base change; do
	decode flash $version > /dev/null
	say "speed flash turn $turn $version $(grep -E 'seconds' "$out/flash.$version.txt" | tr '\n' ' ')"
done; done
echo "== summary"
cat "$out/compare.txt"
exit "$missing"
