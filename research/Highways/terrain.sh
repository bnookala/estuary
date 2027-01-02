#!/bin/bash
# Export one 42 km × 28 km predevelopment survey, including all intersected tiles.
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ $# != 1 && $# != 3 ]]; then
    echo "Usage: research/Highways/terrain.sh SEED [EAST_METRES SOUTH_METRES]" >&2
    exit 1
fi
mkdir -p .native/highways
binary=.native/highways/terrain-export
sources=(Native/EstuaryKit/*.swift research/Highways/Terrain.swift)
# Reuse the build when exploring more seeds. Publish only a completed compile.
for source in "${sources[@]}" research/Highways/terrain.sh; do
    if [[ ! -x "$binary" || "$source" -nt "$binary" ]]; then
        temp=$(mktemp .native/highways/terrain-build.XXXXXX)
        trap 'rm -f "$temp"' EXIT
        swiftc -whole-module-optimization -O -parse-as-library -swift-version 5 \
            -module-cache-path "${SWIFT_MODULE_CACHE:-.native/highways/modules}" \
            "${sources[@]}" -o "$temp"
        mv -f "$temp" "$binary"
        break
    fi
done
"$binary" "$@"
