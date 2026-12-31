#!/bin/bash
# Test the staged transport experiment without starting the renderer.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
mkdir -p .native/trial
work=$(mktemp -d "$PWD/.native/trial/passengers.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/$trial"
cp "$trial"/{Trial*.swift,stage*.py} "$work/$trial/"
GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$work" python3 -B "$work/$trial/stage.py"
src="$work/.native/trial/experiment/Native/EstuaryKit"
cp "$trial/check_new_rail.swift" "$work/main.swift"
swiftc -O -whole-module-optimization -num-threads 4 -swift-version 5 \
    -module-cache-path "$PWD/.native/trial/cache" "$src"/*.swift "$work/main.swift" -o "$work/probe"
if [ "$#" = 0 ]; then set -- {1..8}; fi
"$work/probe" "$@"
