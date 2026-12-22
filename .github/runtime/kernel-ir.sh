#!/bin/bash
# Run branch of issue #1044, never merged: a corpus check in place of the kernel check.
EDIT_PROPERTY_SEEDS="1 2 3 4 5 6 7 8 9 10 11 12" CORPUS_CHECK=edit exec bash "$(dirname "$0")/corpus.sh" llama-3.2-1b-q4 qwen3-0.6b-q8
