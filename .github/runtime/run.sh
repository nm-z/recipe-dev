#!/bin/bash
# Run branch of issue #1044, never merged: the corpus branch with the sliding window of #1087, on the three files whose architecture is gemma3.
CORPUS_FP32=1 CORPUS_STEPS=256 exec bash "$(dirname "$0")/corpus.sh" gemma-3-1b-q8 gemma-3-1b-q4 rnj-1-q4
