#!/bin/bash
# Run branch of issue #1044, never merged: a corpus check in place of the kernel check.
CORPUS_STEPS=1024 exec bash "$(dirname "$0")/corpus.sh" qwen3-0.6b-q8 qwen2.5-0.5b-q8 qwen3-0.6b-q4 qwen2.5-0.5b-q4
