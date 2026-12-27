#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .native/morphology
swiftc -O -whole-module-optimization -parse-as-library -swift-version 5 \
  -module-cache-path .native/cache Native/EstuaryKit/*.swift research/Next/Measure.swift \
  -o .native/morphology/measure
.native/morphology/measure "$@"
