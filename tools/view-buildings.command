#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".native/Estuary.app"
exe="$app/Contents/MacOS/Estuary"
if [[ ! -x "$exe" ]] || [[ -n "$(find Native/Mac Native/EstuaryKit Native/Assets -type f -newer "$exe" -print -quit)" ]]; then
    SWIFT_MODULE_CACHE="${SWIFT_MODULE_CACHE:-$PWD/.native/model-cache}" bash tools/build-mac.sh 1847 "$app"
fi
exec "$exe" --building-viewer
