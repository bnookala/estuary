#!/bin/bash
# Research probes only. Production performance checks live in tools/flight-bench.sh.
set -euo pipefail
cd "$(dirname "$0")/../.."
study=research/FlightHorizon
kit=.native/horizon-kit
mkdir -p "$kit" .native/cache
flags=(-target "$(uname -m)-apple-macosx14.0" -O -swift-version 5 -module-cache-path .native/cache)
swiftc "${flags[@]}" -whole-module-optimization -num-threads 6 -enable-testing -module-name EstuaryKit \
    -emit-module -emit-module-path "$kit/EstuaryKit.swiftmodule" -emit-library \
    Native/EstuaryKit/*.swift -Xlinker -install_name -Xlinker "$PWD/$kit/libEstuaryKit.dylib" \
    -o "$kit/libEstuaryKit.dylib"
flags+=(-parse-as-library -I "$kit" -L "$kit" -lEstuaryKit)
swiftc "${flags[@]}" "$study/Survey.swift" -o "$kit/Survey"
for tool in Continuity Bench; do
    swiftc "${flags[@]}" "$study/prototype/$tool.swift" "$study/prototype/Horizon.swift" -o "$kit/$tool"
done
