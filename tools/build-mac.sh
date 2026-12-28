#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
seed="${1:-1847}"
app="${2:-.native/Estuary.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Native/Mac/Info.plist "$app/Contents/"
cp Native/Assets/{World,Flight}.metal "$app/Contents/Resources/"
cp Native/Assets/Port.esk "$app/Contents/Resources/"
echo "$seed" > "$app/Contents/Resources/Seed.txt"
swiftc -whole-module-optimization -O -parse-as-library -swift-version 5 -module-cache-path "${SWIFT_MODULE_CACHE:-.native/cache}" \
    Native/EstuaryKit/*.swift Native/Mac/*.swift -o "$app/Contents/MacOS/Estuary"
codesign --force --sign - "$app"
echo "$app"
