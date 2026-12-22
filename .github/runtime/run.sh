#!/bin/bash
# cells: kernels
# Run branch of issue 1091, never merged: builds the path probe and all its kernels for one NVIDIA card without the card.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bash "$here/nvidia/build.sh" "$PWD/evidence/nvidia"
