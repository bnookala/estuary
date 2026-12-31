#!/bin/bash
# Test the actual staged kit without starting Metal or touching a capture.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
work=$(mktemp -d "${TMPDIR:-/tmp}/estuary-places.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/$trial"
cp "$trial"/{Trial*.swift,stage*.py} "$work/$trial/"
GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$work" python3 -B "$work/$trial/stage.py"
src="$work/.native/trial/experiment/Native/EstuaryKit"
cp "$trial/check_places.swift" "$work/main.swift"
swiftc -Onone -whole-module-optimization -num-threads 4 -swift-version 5 \
    -module-cache-path "$work/cache" "$src"/*.swift "$work/main.swift" -o "$work/probe"
"$work/probe"
