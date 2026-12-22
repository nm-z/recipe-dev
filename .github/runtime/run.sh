#!/bin/bash
# Throwaway, for issue 981: runs in the linux/cpu job of a run branch, in the source folder of the pushed commit.
# 1. finished kernels and programs with which a GeForce RTX 2050 compares the change with murky, in evidence/card
# 2. the logits of real models on the processor with and without the grid barriers, bit for bit
# 3. the modules for sm_52, gfx900 and gfx1101, and the count of barriers of each graph
set -uo pipefail
root=$PWD
out=$root/evidence/barriers
card=$root/evidence/card
base=9d571b6a460da3402ba82bfe710e509c50788fa2
export RECIPE_CONTEXT=256 CARGO_TERM_COLOR=never CARGO_INCREMENTAL=0
mkdir -p "$out" "$card/cache" /models /build /src /stub /opt/rocm/lib/llvm/bin /opt/cuda
say() { echo "$*" | tee -a "$out/result"; }

hub=https://huggingface.co
fetch() { curl -fsSL --retry 5 --retry-all-errors "$@" || echo "download failed: $*"; }
(
	fetch "$hub/bartowski/SmolLM2-135M-Instruct-GGUF/resolve/main/SmolLM2-135M-Instruct-Q8_0.gguf" -o /models/smollm2.gguf
	fetch "$hub/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf" -o /models/qwen2.5-0.5b-q4_k_m.gguf
	# The header of each shard and a hole of the shard's size: the layout reads no weight.
	for part in 1:10946624 2:682434912 3:54400261312 4:49446841216 5:49668930400 6:34015618784; do
		file=Qwen3.8-Flash-Next-Q8_0-0000${part%%:*}-of-00006.gguf
		fetch -r 0-33554431 "$hub/unsloth/Qwen3.8-Flash-Next-GGUF/resolve/main/Q8_0/$file" -o "/models/$file"
		truncate -s "${part##*:}" "/models/$file"
	done
) &
downloads=$!
# build.rs writes the AMD and NVIDIA templates only where it finds their tools.
pacman -S --noconfirm --needed gawk rocm-device-libs > "$out/pacman.log" 2>&1 || { say "pacman failed"; tail -20 "$out/pacman.log"; }
ln -sf /usr/bin/clang /opt/rocm/lib/llvm/bin/clang
fetch https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/linux-x86_64/cuda_nvcc-linux-x86_64-12.4.131-archive.tar.xz -o /nvcc.tar.xz
echo "7ffba1ada0e4b8c17e451ac7a60d386aa2642ecd08d71202a0b100c98bd74681  /nvcc.tar.xz" | sha256sum -c - && tar -xJf /nvcc.tar.xz -C /opt/cuda --strip-components=1
# The driver library of recdev-980's run branch: it names the RTX 2050 and launches nothing, so Recipe plans and compiles for that card.
clang -O1 -shared -fPIC -w -DMAJOR=8 -DMINOR=6 -DTHREADS=1536 -DSHARED=102400 -DOPTIN=101376 -DDRIVER=13050 -DMEMORY=3974430720ull -o /stub/libcuda.so.1 "$root/.check/cuda.c" || say "no driver library"

# base and change as they are; base0 and change0 without the lane tuner, whose draws change the sums from run to run.
git init -q /src/base && git -C /src/base sparse-checkout set --no-cone '/*' '!/data/' && git -C /src/base fetch -q --depth 1 --filter=blob:none https://github.com/nm-z/recipe-dev.git "$base" && git -C /src/base checkout -q FETCH_HEAD || { say "no base"; exit 1; }
rm -rf /src/base/.git
mkdir -p /src/change && tar -C "$root" --exclude=./data --exclude=./target --exclude=./evidence -cf - . | tar -C /src/change -xf -
for name in base change; do cp -r /src/$name /src/${name}0 && sed -i 's/^lane-tuning = 1$/lane-tuning = 0/' /src/${name}0/Cargo.toml && grep -q '^lane-tuning = 0$' /src/${name}0/Cargo.toml || say "no ${name}0"; done
program() { # program NAME: the library of a source folder and the decode against it
	(cd "/src/$1" && CARGO_TARGET_DIR=/build/$1 cargo build --release --lib) > "$out/build-$1.log" 2>&1 \
		&& rustc --edition=2024 "$root/.check/greedy.rs" --extern recipe="/build/$1/release/librecipe.rlib" -L dependency="/build/$1/release/deps" -o "$card/greedy-$1" >> "$out/build-$1.log" 2>&1 \
		|| { say "$1 does not build"; tail -60 "$out/build-$1.log"; }
}
for pair in "base change" "base0 change0"; do for name in $pair; do program $name & done; wait $(jobs -rp | grep -vx $downloads); done
for name in base change base0 change0; do [ -x "$card/greedy-$name" ] || exit 1; done
rustc --edition=2024 "$root/.check/flash.rs" --extern recipe=/build/change/release/librecipe.rlib -L dependency=/build/change/release/deps -o /build/flash > "$out/build-flash.log" 2>&1 || { say "flash.rs does not build"; tail -40 "$out/build-flash.log"; }
wait $downloads
wrong=0

# The kernels of the card. tile0 has no workgroup barrier where a grid barrier went, none0 no grid barrier between any two such nodes.
finish() { # finish NAME PROGRAM RULE
	local rule=(); [ -z "$3" ] || rule=("BARRIER_RULE=$3")
	mkdir -p "/run/$1"
	env HOME="/run/$1" RECIPE_DEVICE=nv0 LD_LIBRARY_PATH=/stub MODEL=/models/smollm2.gguf STEPS=4 "${rule[@]}" timeout 900 "$card/greedy-$2" > "$out/finish-$1.log" 2>&1
	say "kernels of $1: exit $?, $(find "/run/$1/.cache/recipe/native" -name 'artifact.*' | wc -l) finished"
	mkdir -p "$card/cache/$1" && cp -r "/run/$1/.cache/recipe/native/." "$card/cache/$1/"
}
finish base base "" & finish change change "" & finish base0 base0 "" & wait
finish change0 change0 "" & finish tile0 change0 tile & finish none0 change0 none & wait

export RECIPE_FORCE_CPU=1
layout() { # layout NAME RULE COMMAND...
	local trace=$out/$1-$2.trace
	BARRIER_RULE=$2 RECIPE_TRACE=1 RECIPE_TRACE_REUSE=1 RECIPE_TRACE_NODES=0..0 RECIPE_TRACE_PATH=$trace "${@:3}" > "$out/$1-$2.log" 2>&1
	local code=$? checked
	checked=$(gawk -f "$root/.check/ranges.awk" "$trace") || wrong=1
	say "$1 layout by the $2 rule: exit $code, $(tail -1 <<< "$checked"), barriers passed in a forward: $(grep '^barriers window' "$trace" | grep -o 'total:[0-9]*' | sort | uniq -c | tr -s ' \n' ' ')"
	[ $code = 0 ] || tail -5 "$out/$1-$2.log"
	gzip -f "$trace"
}
for rule in amd nvidia; do HOLLOW=1 MODEL=/models/Qwen3.8-Flash-Next-Q8_0-00001-of-00006.gguf layout flash-next $rule /build/flash; done

greedy() { # greedy NAME PROGRAM RULE EXPECTED
	local log=$out/$model-$1.log same=reference
	if [ -n "$3" ]; then export BARRIER_RULE=$3; else unset BARRIER_RULE; fi
	RECIPE_REFERENCE_WRITE=/tmp/$1.logits "$card/greedy-$2" > "$log" 2>&1 || { say "$model $1 exit $?"; tail -20 "$log"; wrong=1; return; }
	if [ "$1" != base-1 ]; then
		if cmp -s /tmp/base-1.logits "/tmp/$1.logits"; then same=equal; else same=different; fi
		[ $same = "$4" ] || wrong=1
	fi
	say "$model $1: logits $same $(sha256sum < "/tmp/$1.logits" | cut -c1-16), $(grep ^steps_per_second "$log"), $([ "$(grep ^ids "$log")" = "$(grep ^ids "$out/$model-base-1.log")" ] && echo "ids equal" || echo "ids different")"
	[ "$1" = base-1 ] || rm -f "/tmp/$1.logits"
}
# Three runs of each rule on three models, the expert model among them, are in run 50974093559.
for model in qwen2.5-0.5b-q4_k_m; do
	export MODEL=/models/$model.gguf STEPS=32
	greedy base-1 base "" reference
	greedy keep-1 change "" equal
	for round in 1; do
		greedy amd-$round change amd equal
		greedy nvidia-$round change nvidia equal
	done
	greedy none-1 change none different
	unset BARRIER_RULE
	for rule in keep amd nvidia; do STEPS=2 layout $model $rule "$card/greedy-change"; done
	mkdir -p "/gpu/$model"
	STEPS=1 GPU_IR=/gpu/$model "$card/greedy-change" > "$out/$model-gpu.log" 2>&1 || { say "$model gpu modules exit $?"; tail -20 "$out/$model-gpu.log"; wrong=1; }
done

module() { # module FILE: the count of node ends and the compiler of each target
	local file=$1 name chip chips text
	name=$(basename "$(dirname "$file")")-$(basename "$file" .ll)
	text="$name: $(gawk '/^define /{inside = /@recipe_model_block/} inside && /call void @grid_barrier/{grid++} inside && /^call void @(recipe.workgroup.barrier|llvm.nvvm.barrier0)\(\)/{group++} END{print grid + 0 " grid barriers, " group + 0 " workgroup barriers in the distinct blocks"}' "$file")"
	timeout 600 llvm-as "$file" -o "$file.bc" 2> "$out/$name.err" || text="$text; is no valid module"
	case $name in *-amd-*) chips="gfx900 gfx1101" ;; *) chips=sm_52 ;; esac
	for chip in $chips; do
		if timeout 900 llc -O1 -mcpu=$chip $([ $chip != sm_52 ] || echo -mattr=+ptx71) "$file.bc" -o "$file.s" 2>> "$out/$name.err"; then text="$text; compiles for $chip"; else text="$text; does not compile for $chip: $(grep -v '^$' "$out/$name.err" | tail -1 | grep -o '[^:]*$')"; fi
	done
	case $name in *-nvidia-*) [ -s "$file.s" ] && { timeout 600 /opt/cuda/bin/ptxas -c -arch=sm_52 "$file.s" -o "$file.o" > "$out/$name.ptxas" 2>&1; text="$text; ptxas exit $? $(head -2 "$out/$name.ptxas" | tr '\n' ' ')"; } ;; esac
	say "$text"
}
for file in /gpu/*/*.ll; do module "$file" & done
wait
unset RECIPE_FORCE_CPU RECIPE_CONTEXT
echo; echo "=== result, wrong=$wrong"; cat "$out/result"
exit $wrong
