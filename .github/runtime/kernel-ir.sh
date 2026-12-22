#!/bin/bash
# Run branch of issue #1044, never merged: the corpus in place of the kernel check.
CORPUS_STEPS=128 exec bash "$(dirname "$0")/corpus.sh" qwen3-0.6b-q8 qwen3-0.6b-q4 llama-3.2-1b-q8 llama-3.2-1b-q4 qwen2.5-0.5b-q8 qwen2.5-0.5b-q4 gemma-3-1b-q8 gemma-3-1b-q4
