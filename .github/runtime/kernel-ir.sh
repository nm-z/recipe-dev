#!/bin/bash
# Run branch of issue #1044, never merged: a corpus check in place of the kernel check.
CORPUS_STEPS=64 exec bash "$(dirname "$0")/corpus.sh" rnj-1-q4 mistral-7b-q4 gemma-4-e2b-q4
