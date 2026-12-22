#!/bin/bash
# Run branch of issue #1044, never merged: the corpus with the table llamacpp, whose int8 sums take the blocks of their weights.
export CORPUS_CONFIG=llamacpp
here=$(dirname "$0")
status=0
CORPUS_STEPS=1024 bash "$here/corpus.sh" llama-3.2-1b-q8 llama-3.2-1b-q4 || status=1
CORPUS_STEPS=128 bash "$here/corpus.sh" phi-3.5-mini-q4 mistral-7b-q4 rnj-1-q4 || status=1
exit $status
