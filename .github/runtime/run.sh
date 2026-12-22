#!/bin/bash
# Run branch of issue #1079, never merged: Gemma 3 with int8 activations rounded over the blocks of the weights, against llama.cpp on the file.
here=$(cd "$(dirname "$0")" && pwd)
export CORPUS_WORK=/tmp/corpus
for config in llamacpp-kv32 llamacpp; do
	echo "== profile $config"
	CORPUS_CONFIG=$config CORPUS_OUT=evidence/$config bash "$here/corpus.sh" gemma-3-1b-q8 gemma-3-1b-q4
done
exit 0
