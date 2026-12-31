#!/bin/bash
# CPU-only checks on the exact Swift survey and apron model. Instrument
# an isolated staging directory so the renderer keeps its unmodified sources.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
mkdir -p .native/trial
work=$(mktemp -d "$PWD/.native/trial/site-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/$trial"
cp "$trial"/{Trial*.swift,stage*.py} "$work/$trial/"
GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$work" python3 -B "$work/$trial/stage.py"
src="$work/.native/trial/experiment/Native/EstuaryKit"
sed -i '' 's/^enum TrialAir {/enum TrialAir { static var captured: SiteModel!/;s/^        var out = CivicBatch()/        captured = air.model; var out = CivicBatch()/' "$src/TrialAir.swift"
cp "$trial/check_airports.swift" "$work/main.swift"
swiftc -O -whole-module-optimization -num-threads 4 -swift-version 5 \
    -module-cache-path "$PWD/.native/trial/cache" "$src"/*.swift "$work/main.swift" -o "$work/probe"
"$work/probe" "${1:-1}" "${2:-520}"
