#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
python3 research/Highways/Trial/stage.py
out="$PWD/.native/trial"
mkdir -p "$out"/{survey,before,after}
export SWIFT_MODULE_CACHE="$out/cache"
bash "$out/experiment/tools/build-mac.sh" 1847 "$out/after.app"
