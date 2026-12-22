#!/bin/bash
# Run branch of issue 1123, never merged.
# run.sh			on the runner: builds the three programs and runs the case on the processor, two dies against one
# run.sh cut FILE		fetches the first four blocks of the Q2_0 file of Flash-Next (3.8 GB); needs the network and no card
# run.sh dies A.B FILE		on the cards: the suite's group of dies and the four blocks on A and on A.B, then the programs of both dies
set -uo pipefail
suite=${SUITE:-work/suite} flash=${FLASH:-work/flash} cut=${CUT:-work/cut}
mkdir -p evidence work
fetch() {
	base=https://huggingface.co/ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF/resolve/ed59f92082b1e93c0e96d60a8b11aab089b52f09/Q2_0/Qwen3.8-Flash-Next-GSQ-RCO-Q2_0
	"$cut" 4 "$1" $base-0000{1,2}-of-00002.gguf
}
dies() {
	local code=0 first=${1%%.*}
	export FLASH_STEPS=${FLASH_STEPS:-32} FLASH_PROMPT="The capital of France is" GGUF=$2
	RECIPE_SUITE_GROUP=dies RECIPE_SUITE_DIES=$1 RECIPE_SUITE_ROOT=$PWD/.github/runtime RECIPE_SUITE_WORK=$PWD/work RECIPE_EVIDENCE=$PWD/evidence/dies.json "$suite" || code=1
	for devices in "$first" "$1"; do
		echo "== four blocks on $devices"
		RECIPE_DEVICE=$devices timeout 900 "$flash" || { echo "$devices failed: $?"; code=1; }
	done
	echo "== the program of each die"
	RECIPE_EXPORT=$PWD/evidence/flash RECIPE_DEVICE=$1 "$flash" || code=1
	ls -l evidence/flash.die* || code=1
	echo "dies exit $code"
	return $code
}
case ${1:-runner} in
	cut) fetch "$2" ;;
	dies) dies "$2" "$3" 2>&1 | tee evidence/dies.log; exit "${PIPESTATUS[0]}" ;;
	runner)
		link="--extern recipe=target/release/librecipe.rlib -L dependency=target/release/deps"
		rustc -O --edition=2024 -o work/cut .github/runtime/cut.rs && rustc --edition=2024 .github/runtime/flash.rs $link -o work/flash && rustc --edition=2024 .github/runtime/suite.rs $link -o work/suite || exit 1
		fetch work/q2.gguf || exit 1
		FLASH_STEPS=8 bash "$0" dies cpu.cpu "$PWD/work/q2.gguf"
		code=$?
		# The programs are large; the node tables tell what each die computes.
		rm -f work/q2.gguf* evidence/flash.die*.ll evidence/flash.die*.so
		exit $code ;;
esac
