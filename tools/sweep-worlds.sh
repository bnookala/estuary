#!/bin/bash
# Defaults to a fresh random batch. All arguments go to WorldSweep.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .native
binary=$(mktemp .native/sweep-worlds.XXXXXX)
trap 'rm -f "$binary"' EXIT
swiftc -whole-module-optimization -O -parse-as-library -swift-version 5 \
    -module-cache-path "${SWIFT_MODULE_CACHE:-.native/cache}" \
    Native/EstuaryKit/*.swift tools/WorldSweep.swift -o "$binary"
"$binary" "$@"
