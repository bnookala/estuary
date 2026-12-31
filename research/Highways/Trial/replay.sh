#!/bin/bash
# Archive previous trial versions without touching the user's source tree.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
round="${1:-04}"
case "$round" in
    01|02|03|04) ;;
    *) echo "Usage: $0 [01|02|03|04]" >&2; exit 2 ;;
esac
folder="$PWD/.native/trial"
mkdir -p "$folder"
run=$(mktemp -d "$folder/replay.XXXXXX")
export SWIFT_MODULE_CACHE="$folder/cache"
build_archived_trial() {
    local revision="$1" side="$2" archive="$run/$2"
    mkdir -p "$archive"
    git archive "$revision" "$trial" | tar -xf - -C "$archive"
    GIT_DIR="$(git rev-parse --absolute-git-dir)" GIT_WORK_TREE="$archive" \
        python3 -B "$archive/$trial/stage.py"
    bash "$archive/.native/trial/experiment/tools/build-mac.sh" 1847 "$run/$side.app"
}
one=2bdfaa999adc861f772d8628f53258ca79a63642
two=d54b28fa0134808bcfa812a42bf09697569e7e68
three=d4e00d7f6f956d041acd5203dff5156b2e3fea2c
if [[ "$round" == 01 ]]; then
    mkdir -p "$run/baseline"
    git archive b51a4be6243d7c38b7a4ebc6c318f7e883c9f969 Native/Assets Native/Mac Native/EstuaryKit tools/build-mac.sh |
        tar -xf - -C "$run/baseline"
    bash "$run/baseline/tools/build-mac.sh" 1847 "$run/before.app"
    build_archived_trial "$one" after
elif [[ "$round" == 02 ]]; then
    build_archived_trial "$one" before
    build_archived_trial "$two" after
elif [[ "$round" == 03 ]]; then
    build_archived_trial "$two" before
    build_archived_trial "$three" after
else
    build_archived_trial "$three" before
    python3 -B "$trial/stage.py"
    bash "$folder/experiment/tools/build-mac.sh" 1847 "$run/after.app"
fi
cp "$trial/Round$round.json" "$run/manifest.json"
for side in before after; do
    python3 -B "$trial/capture.py" "$run/manifest.json" "$side" --app "$run/$side.app"
done
if [[ "$round" == 03 || "$round" == 04 ]]; then
    mkdir -p "$run/follow"
    cp "$trial/Round${round}Further.json" "$run/follow/manifest.json"
    for side in before after; do
        python3 -B "$trial/capture.py" "$run/follow/manifest.json" "$side" --app "$run/$side.app"
    done
    python3 -B "$trial/review.py" "$run/follow/manifest.json" --name "Highways · Further views $round $(basename "$run")"
fi
if [[ "$round" == 04 ]]; then
    mkdir -p "$run/field"
    cp "$trial/Round04Airports.json" "$run/field/manifest.json"
    for side in before after; do
        python3 -B "$trial/capture.py" "$run/field/manifest.json" "$side" --app "$run/$side.app"
    done
    python3 -B "$trial/review.py" "$run/field/manifest.json" --name "Highways · Airports $round $(basename "$run")"
fi
python3 -B "$trial/review.py" "$run/manifest.json" --name "Highways · Replay $round $(basename "$run")"
echo "$run/review.html"
