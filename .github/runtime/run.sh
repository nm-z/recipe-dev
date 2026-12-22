#!/bin/bash
# Run branch of issue #1044, never merged: the corpus with the table llamacpp, whose int8 sums take the blocks of their weights.
export CORPUS_CONFIG=llamacpp
here=$(dirname "$0")
status=0
CORPUS_STEPS=1024 bash "$here/corpus.sh" qwen3-0.6b-q8 qwen3-0.6b-q4 qwen2.5-0.5b-q8 qwen2.5-0.5b-q4 || status=1
CORPUS_STEPS=128 bash "$here/corpus.sh" qwen3.5-0.8b-q8 qwen3.5-0.8b-q4 || status=1
exit $status
