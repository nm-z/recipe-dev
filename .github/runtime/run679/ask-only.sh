#!/bin/bash
# Stands in the place of clang: it answers the question for the processor's name (-### prints commands and runs none), and refuses every compilation.
for word in "$@"; do [ "$word" = "-###" ] && exec -a clang /mnt/ask/clang "$@"; done
echo "refused: no compiler on this machine: $*" >&2; exit 1
