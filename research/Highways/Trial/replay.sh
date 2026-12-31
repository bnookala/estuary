#!/bin/bash
# Rebuild both sides. Archived scripts extract only the native source
# snapshot and are staged outside the developer's checkout.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
round="${1:-02}"
case "$round" in
    01|02) ;;
    *) echo "Usage: $0 [01|02]" >&2; exit 2 ;;
esac
folder="$PWD/.native/trial"
mkdir -p "$folder"
run=$(mktemp -d "$folder/replay.XXXXXX")
export SWIFT_MODULE_CACHE="$folder/cache"
archive="$run/round-one"
mkdir -p "$archive"
git archive 2bdfaa999adc861f772d8628f53258ca79a63642 "$trial" | tar -xf - -C "$archive"
GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$archive" \
    python3 -B "$archive/$trial/stage.py"
first="$archive/.native/trial/experiment/tools/build-mac.sh"
if [[ "$round" == 01 ]]; then
    mkdir -p "$run/baseline"
    git archive b51a4be6243d7c38b7a4ebc6c318f7e883c9f969 Native/Assets Native/Mac Native/EstuaryKit tools/build-mac.sh |
        tar -xf - -C "$run/baseline"
    bash "$run/baseline/tools/build-mac.sh" 1847 "$run/before.app"
    bash "$first" 1847 "$run/after.app"
else
    bash "$first" 1847 "$run/before.app"
    python3 -B "$trial/stage.py"
    bash "$folder/experiment/tools/build-mac.sh" 1847 "$run/after.app"
fi
cp "$trial/Round$round.json" "$run/manifest.json"
for side in before after; do
    python3 -B "$trial/capture.py" "$run/manifest.json" "$side" --app "$run/$side.app"
done
python3 -B "$trial/review.py" "$run/manifest.json" --name "Highways · Replay $round $(basename "$run")"
echo "$run/review.html"
