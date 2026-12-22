#!/bin/bash
# Proof for issue 1091: every path of every target gives the exact sums, and what each path compiles to.
# Usage: proof.sh RECIPE_SOURCE
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source=$(realpath "$1")
work=$(mktemp -d)
cd "$work" || exit 2
{
	awk '/^\/\/\/ One lossless way to compute a packed sum/ {p = 1} /^\/\/\/ The staged activation records of an int sum/ {p = 0} p' "$source/recipe.rs"
	for name in install_path strip_definition definition_span nvidia_sm; do awk -v start="^fn $name\\\\(" '$0 ~ start {p = 1} p {print} p && /^}$/ {exit}' "$source/recipe.rs"; done
	awk '/^fn path_helpers\(/ {p = 1} p {print} p && /^}$/ {exit}' "$source/build.rs"
} > paths.inc
cp "$here/gen.rs" "$here/proof.c" .
mkdir out
rustc --edition=2024 -A warnings -O gen.rs -o gen && ./gen out || exit 2
echo "== exact sums"
for module in out/run-*.ll; do opt -O2 -mcpu=x86-64-v3 -mtriple=x86_64-unknown-linux-gnu "$module" -o "${module%.ll}.bc" && llc -O2 -mcpu=x86-64-v3 -mtriple=x86_64-unknown-linux-gnu -relocation-model=pic -filetype=obj "${module%.ll}.bc" -o "${module%.ll}.o" & done; wait
clang -std=c11 -O2 -Wall -Iout proof.c out/run-*.o -o proof && ./proof; exact=$?
echo "== the gfx900 form before this change"
llc -mcpu=gfx900 out/old-gfx900.ll -o - 2>&1 | grep -m1 -i -E 'cannot select|error'
echo "== toolkit"
release=https://developer.download.nvidia.com/compute/cuda/redist
get() { curl -fsSL --retry 4 --retry-all-errors -o "$1.tar.xz" "$release/$1/linux-x86_64/$1-linux-x86_64-$2-archive.tar.xz" && echo "$3  $1.tar.xz" | sha256sum -c --quiet - && mkdir -p cuda && tar -xJf "$1.tar.xz" -C cuda --strip-components=1; }
get cuda_nvcc 11.8.89 7ee8450dbcc16e9fe5d2a7b567d6dec220c5894a94ac6640459e06231e3b39a5 &
get cuda_cuobjdump 11.8.86 28218273db8ffeb3ae4b31bfb4e4d90f0ae3373454c7970703c063dfd0377ba7 &
get cuda_nvdisasm 11.8.86 9c1a92d012ec7e63334863a70f8c48b25d3a7df13253813318454358eeaa4400 &
wait
PATH=$work/cuda/bin:$PATH
ptxas --version | tail -2 | head -1
# One line for each kernel: the instructions, most frequent first.
tally() { awk -v target="$1" -v path="$2" '
	function flush() { if (kernel == "") return; n = asorti(count, names, "@val_num_desc"); line = ""; for (i = 1; i <= n && i <= 14; i++) line = line " " names[i] ":" count[names[i]]; printf "%s\t%s\t%s\t%d\t%s\n", target, path, kernel, total, line; delete count; total = 0 }
	$1 == "KERNEL" { flush(); kernel = $2; next }
	{ count[$1]++; total++ }
	END { flush() }'; }
pacman -S --noconfirm --needed gawk > /dev/null 2>&1
echo "== instructions: target path kernel total"
one() {
	local module=$1 name target path
	name=${module#out/count-}; name=${name%.ll}; target=${name%%-*}; path=${name#*-}
	opt -O2 "$module" -o "$module.bc" || return
	case $target in
		gfx*) llc -O3 -mcpu="$target" "$module.bc" -o "$module.s" && awk '/^(su16|ss16|number):/ {sub(":.*", "", $1); print "KERNEL", $1; on = 1; next} /^\.Lfunc_end/ {on = 0} on && /^\t[vsdg][a-z]*_/ {print $1}' "$module.s" | tally "$target" "$path" ;;
		sm_*) llc -O2 -mcpu="$target" -mattr=+ptx71 "$module.bc" -o "$module.ptx" && ptxas -arch="$target" -O3 -o "$module.cubin" "$module.ptx" && cuobjdump -sass "$module.cubin" | awk '/Function :/ {print "KERNEL", $3; next} /^ *\/\*[0-9a-f]+\*\/ / {name = $2; if (name == "{") name = $3; if (name ~ /^@/) name = ($2 == "{") ? $4 : $3; sub(/;$/, "", name); split(name, part, "."); if (part[1] == "XMAD" || part[1] == "VMAD") print part[1]; else print part[1]}' | tally "$target" "$path" ;;
	esac
}
export -f one tally
for module in out/count-*.ll; do one "$module" > "$module.count" 2>&1 & done; wait
cat out/count-*.count
echo "== the halves of sm_52"
cuobjdump -sass out/count-sm_52-int16-halves.ll.cubin | grep -m8 XMAD
echo "== the packed form of gfx900 and the 16-bit forms"
grep -h -m4 'v_pk_mad\|v_pk_mul' out/count-gfx900-packed-int16.ll.s
grep -h -m4 'v_mad_i32\|v_mul_i32\|v_mad_i16' out/count-gfx900-int16-halves.ll.s
echo "== the forms of the processor for sixteen unsigned and signed codes"
list() { awk -v f="$1" '$1 == f ":" {on = 1} /^\.Lfunc_end/ {on = 0} on && /^\t[a-z]/ {printf " %s", $1} END {print ""}'; }
for path in vector pmaddubsw; do for f in su16 ss16; do printf "x86-64-v3 %s %s:" $path $f; opt -O2 -mcpu=x86-64-v3 -mtriple=x86_64-unknown-linux-gnu out/list-cpu_$path.ll | llc -O2 -mcpu=x86-64-v3 -mtriple=x86_64-unknown-linux-gnu | list cpu_${path}_$f; done; done
for cpu in alderlake znver4; do for f in su16 ss16; do printf "%s vpdpbusd %s:" $cpu $f; opt -O2 -mcpu=$cpu -mtriple=x86_64-unknown-linux-gnu out/list-cpu_vpdpbusd.ll | llc -O2 -mcpu=$cpu -mtriple=x86_64-unknown-linux-gnu | list cpu_vpdpbusd_$f; done; done
for f in su16 ss16; do printf "aarch64+dotprod vector %s:" $f; opt -O2 -mtriple=aarch64-unknown-linux-gnu out/list-cpu_vector.ll | llc -O2 -mtriple=aarch64-unknown-linux-gnu -mattr=+dotprod | list cpu_vector_$f; done
exit $exact
