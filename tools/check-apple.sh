#!/bin/bash
# Compile the host-independent Swift adapter for both device SDKs without
# provisioning profiles. The app compiles World.metal on its own device.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .native
for sdk in iphoneos appletvos; do
    if [[ "$sdk" == iphoneos ]]; then triple=arm64-apple-ios17.0
    else triple=arm64-apple-tvos17.0
    fi
    xcrun --sdk "$sdk" swiftc -target "$triple" -sdk "$(xcrun --sdk "$sdk" --show-sdk-path)" \
        -module-cache-path .native/cache -parse-as-library -emit-library -static \
        -module-name EstuaryKit Native/EstuaryKit/*.swift -o ".native/EstuaryKit-$sdk.a"
    echo "Built EstuaryKit for $sdk"
done
