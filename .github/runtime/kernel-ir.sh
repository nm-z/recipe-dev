#!/bin/bash
# Run branch of issue #1044, never merged: a corpus check in place of the kernel check.
CORPUS_STEPS=128 exec bash "$(dirname "$0")/corpus.sh" qwen3.5-0.8b-q8 qwen3.5-0.8b-q4 phi-3.5-mini-q4 gemma-3-1b-q8 rnj-1-q4
