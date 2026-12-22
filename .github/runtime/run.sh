#!/bin/bash
# Run branch of issue 1123, never merged: the kernels of the first four blocks of the Q2_0 file of Flash-Next,
# compiled here for another processor. The machine that has it holds the model and starts no compiler.
# cpu-query.txt is that processor's answer to `clang -march=native -###`, which names it in a kernel's key.
set -uo pipefail
mkdir -p evidence work
{
	version=23.1.4-1
	for package in clang clang-libs llvm-libs compiler-rt llvm lld; do echo "https://archive.archlinux.org/packages/${package:0:1}/$package/$package-$version-x86_64.pkg.tar.zst"; done > work/packages
	pacman -U --noconfirm $(cat work/packages) > work/pacman.log 2>&1 || { tail -20 work/pacman.log; exit 1; }
	clang --version | head -1
	link="--extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps"
	rustc -O --edition=2024 -o work/cut .github/runtime/cut.rs && rustc --edition=2024 .github/runtime/flash.rs $link -o work/flash && rustc --edition=2024 .github/runtime/plan.rs $link -o work/plan || exit 1
	base=https://huggingface.co/ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF/resolve/ed59f92082b1e93c0e96d60a8b11aab089b52f09/Q2_0/Qwen3.8-Flash-Next-GSQ-RCO-Q2_0
	# The kernels follow from the header; no tensor is fetched.
	CUT_HOLES=1 work/cut 4 work/q2.gguf $base-0000{1,2}-of-00002.gguf || exit 1
	real=$(readlink -f /usr/bin/clang); rm /usr/bin/clang
	cat > /usr/bin/clang <<WRAPPER
#!/bin/bash
for word in "\$@"; do [ "\$word" = -march=native ] && { cat "$PWD/.github/runtime/cpu-query.txt" >&2; exit 0; }; done
exec -a clang "$real" "\$@"
WRAPPER
	chmod 755 /usr/bin/clang
	export HOME=$PWD/work/home GGUF=$PWD/work/q2.gguf FLASH_STEPS=8 FLASH_PROMPT="The capital of France is"
	mkdir -p "$HOME"
	for devices in cpu cpu.cpu; do
		time RECIPE_EXPORT=$PWD/work/flash-$devices RECIPE_DEVICE=$devices work/flash || exit 1
	done
	find work/home -name 'artifact.*' -printf '%s %P\n'
	tar -C work/home -czf evidence/kernels.tar.gz .cache/recipe/native
	cp work/flash work/cut work/*.tsv evidence/
	ls -l evidence
	echo "kernels exit 0"
	code=0
	for blocks in 4 8 24 48; do
		echo "== the memory of $blocks blocks"
		CUT_HOLES=1 work/cut $blocks work/plan.gguf $base-0000{1,2}-of-00002.gguf || exit 1
		time GGUF=$PWD/work/plan.gguf RECIPE_DEVICE=cpu timeout 600 work/plan || { echo "$blocks blocks failed: $?"; code=1; }
		rm -f work/plan.gguf
	done
	echo "plan exit $code"
	exit $code
} 2>&1 | tee evidence/kernels.log
exit "${PIPESTATUS[0]}"
