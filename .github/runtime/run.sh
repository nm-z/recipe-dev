#!/bin/bash
# Run branch of issue #982, never merged: the installed program before and after the fusion on two models, then one NVIDIA
# program of each commit for a machine with a card and no compiler.
here=$(cd "$(dirname "$0")" && pwd)/compare
bash "$here/compare.sh" 9d571b6a460da3402ba82bfe710e509c50788fa2
status=$?
bash "$here/card.sh" || echo "the card programs were not built"
exit $status
