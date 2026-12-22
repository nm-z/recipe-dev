#!/bin/bash
# Run branch of issue #1044, never merged.
CORPUS_FP32=1 CORPUS_STEPS=1024 exec bash "$(dirname "$0")/corpus.sh" llama-3.2-1b-q8 llama-3.2-1b-q4
