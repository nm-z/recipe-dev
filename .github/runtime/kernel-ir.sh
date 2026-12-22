#!/bin/bash
# Run branch of issue #1047, never merged: a logit comparison in place of the kernel check.
exec bash "$(dirname "$0")/compare.sh" 4097 llama-3.2-1b-q4 qwen3-0.6b-q4
