#!/usr/bin/env bash
set -euo pipefail
repo=${1:?Root repository path required}
destination=${2:?New isolated Archy destination required}
[[ $(hostname -s) == archy ]] || { printf 'Link reproduction requires archy\n' >&2; exit 2; }
commit=3273b30cd162d5c63309f34001d3383cbff5c98b
[[ ! -e $destination ]] || { printf 'Destination already exists\n' >&2; exit 2; }
mkdir -p "$destination"
git -C "$repo" archive "$commit" | tar -x -C "$destination"
cd "$destination"
make -B recipe > legacy-link.log 2>&1
file recipe
readelf -h recipe
