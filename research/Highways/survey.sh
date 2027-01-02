#!/bin/bash
# Run from anywhere in this checkout. Uses the same compiler mode as WorldSweep.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .native/highways
binary=$(mktemp .native/highways/survey.XXXXXX)
trap 'rm -f "$binary"' EXIT
swiftc -whole-module-optimization -O -parse-as-library -swift-version 5 \
    -module-cache-path "${SWIFT_MODULE_CACHE:-.native/highways/modules}" \
    Native/EstuaryKit/*.swift research/Highways/Survey.swift -o "$binary"
"$binary"
