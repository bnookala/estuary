#!/bin/bash
# Use a trusted Window Seat checkout. Only read the application sources/assets.
set -euo pipefail
cd "$(dirname "$0")/../.."
ws=$(cd "${1:?Pass an absolute path to Window Seat}" && pwd)
out=${2:-.native/window-seat-audit}
mkdir -p "$out/cache"
here=tools/airport-audit
native="$ws/Apple/Native"
if [[ "${1:-}" != /* ]]; then echo 'Use an absolute checkout path'; exit 1; fi
git rev-parse HEAD > "$out/engine-revision"
git -C "$ws" rev-parse HEAD > "$out/host-revision"
python3 -B "$here/extract.py" "$ws" "$out"

# Run the scheduled flights through the host player without app dependencies.
swiftc -O -whole-module-optimization -num-threads 8 -swift-version 5 -parse-as-library \
    -module-cache-path "$out/cache" Native/EstuaryKit/*.swift "$here/Survey.swift" "$here/Acceptance.swift" "$native/AirportReplay.swift" -o "$out/survey"
"$out/survey" "$out/sites.json"

# Keep the original distance-only reader as a negative control in a scratch file. Never patch the host.
{
    sed -n '/^private struct Motion {/,/^private struct Turn {/p; /^struct TakeoffRoll {/,/^struct FlightTrack {/p' \
        "$native/Simulation.swift" | grep -vE '^private struct Turn |^struct FlightTrack '
    cat "$here/Probe.swift"
} > "$out/Combined.swift"
swiftc -O -swift-version 5 -parse-as-library -module-cache-path "$out/cache" \
    "$native/Airports.swift" "$out/Combined.swift" -o "$out/probe"
"$out/probe" "$native" "$out/sites.json" "$out/native.json"
python3 -B "$here/intersection.py" "$ws" "$out" > "$out/mesh.json"
node "$here/crew.mjs" "$ws" "$out"
node "$here/measure.mjs" "$out"
