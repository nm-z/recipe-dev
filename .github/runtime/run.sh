#!/bin/bash
# Run branch of issue #1079, never merged: both Gemma 3 files in the int8 profile, 1024 steps, against llama.cpp on the file.
CORPUS_CONFIG=llamacpp bash "$(dirname "$0")/corpus.sh" gemma-3-1b-q8 gemma-3-1b-q4
exit 0
