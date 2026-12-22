#!/bin/bash
# Run branch of issue #1044, never merged: a corpus check in place of the kernel check.
CORPUS_STEPS=1024 exec bash "$(dirname "$0")/corpus.sh" llama-3.2-1b-q8 llama-3.2-1b-q4 mistral-7b-q4
