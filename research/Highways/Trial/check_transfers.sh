#!/bin/bash
# Exercise the actual staged kit outside the renderer. No review manifests.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
mkdir -p .native/trial
work=$(mktemp -d "$PWD/.native/trial/transfers.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/$trial"
cp "$trial"/{Trial*.swift,stage*.py} "$work/$trial/"
GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$work" python3 -B "$work/$trial/stage.py"
src="$work/.native/trial/experiment/Native/EstuaryKit"
cp "$trial/check_transfers.swift" "$work/main.swift"
swiftc -O -whole-module-optimization -num-threads 5 -swift-version 5 \
    -module-cache-path "$PWD/.native/trial/cache" "$src"/*.swift "$trial/check_ports.swift" "$work/main.swift" -o "$work/probe"
"$work/probe" "$@"
