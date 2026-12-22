#!/bin/bash
# Run branch of issue #1044, never merged.
CORPUS_CHECK=train exec bash "$(dirname "$0")/corpus.sh" gemma-3-270m-q8
