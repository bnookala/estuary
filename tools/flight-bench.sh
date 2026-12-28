#!/bin/bash
# Optimized offscreen performance and geometry checks. Run from a macOS
# login session with a Metal device. The kit loads shaders from the source tree.
set -euo pipefail
cd "$(dirname "$0")/.."
root=.native/flight-bench
mkdir -p "$root" .native/cache
flags=(-target "$(uname -m)-apple-macosx14.0" -O -module-cache-path .native/cache)
swiftc "${flags[@]}" -swift-version 5 -enable-testing -module-name EstuaryKit \
    -emit-module -emit-module-path "$root/EstuaryKit.swiftmodule" -emit-library \
    Native/EstuaryKit/*.swift -Xlinker -install_name -Xlinker "$PWD/$root/libEstuaryKit.dylib" \
    -o "$root/libEstuaryKit.dylib"
for tool in FlightBench FlightContinuity; do
    swiftc "${flags[@]}" -parse-as-library -I "$root" -L "$root" -lEstuaryKit \
        "tools/$tool.swift" -o "$root/$tool"
done
"$root/FlightBench"
"$root/FlightBench" --clear
"$root/FlightBench" --cruise
"$root/FlightBench" --stream
"$root/FlightContinuity"
