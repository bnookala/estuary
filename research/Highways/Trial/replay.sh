#!/bin/bash
# Re-run the same inspection cameras. The manifest supplies no road geometry.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
folder="$PWD/.native/trial"
mkdir -p "$folder/baseline"
git archive b51a4be6243d7c38b7a4ebc6c318f7e883c9f969 Native/Assets Native/Mac Native/EstuaryKit tools/build-mac.sh |
    tar -xf - -C "$folder/baseline"
export SWIFT_MODULE_CACHE="$folder/cache"
bash "$folder/baseline/tools/build-mac.sh" 1847 "$folder/before.app"
bash "$trial/build.sh"
run=$(mktemp -d "$folder/replay.XXXXXX")
cp "$trial/Round01.json" "$run/manifest.json"
for side in before after; do
    python3 "$trial/capture.py" "$run/manifest.json" "$side" --app "$folder/$side.app"
done
python3 "$trial/review.py" "$run/manifest.json" --name "Highways · Replay $(basename "$run")"
echo "$run/review.html"
