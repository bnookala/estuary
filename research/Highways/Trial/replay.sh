#!/bin/bash
# Archive previous trial versions without touching the user's source tree.
set -euo pipefail
cd "$(dirname "$0")/../../.."
trial=research/Highways/Trial
round="${1:-07}"
case "$round" in
    01|02|03|04|05|06|06b|07) ;;
    *) echo "Usage: $0 [01|02|03|04|05|06|06b|07]" >&2; exit 2 ;;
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
four=c967a3bee8f87d33574aee2690acc09a4884c483
five=d9afd597340022047f7ab70d5ba207873d8c6690
six=67fa9b1ca6d289f9455399bfefbc5efff1b59bf1
revised=7dce664a35b8f61880b41f12824f697181d4a923
if [[ "$round" == 06b || "$round" == 07 ]]; then
    if [[ "$round" == 07 ]]; then
        build_archived_trial "$revised" before
        python3 -B "$trial/stage.py"
        bash "$folder/experiment/tools/build-mac.sh" 1847 "$run/after.app"
        set -- --seventh
        extra=visits
    else
        build_archived_trial "$six" before
        build_archived_trial "$revised" after
        set --
        extra=
    fi
    python3 -B "$trial/revision.py" prepare "$run" "$@"
    for group in . field follow ends terminal harbour railway streets dayout travel shore gates $extra; do
        for side in before after; do
            python3 -B "$trial/capture.py" "$run/$group/manifest.json" "$side" --app "$run/$side.app"
        done
    done
    python3 -B "$trial/revision.py" publish "$run" "$@"
    echo "$run/gallery.html"
    exit
fi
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
elif [[ "$round" == 04 ]]; then
    build_archived_trial "$three" before
    build_archived_trial "$four" after
elif [[ "$round" == 05 ]]; then
    build_archived_trial "$four" before
    build_archived_trial "$five" after
else
    build_archived_trial "$five" before
    build_archived_trial "$six" after
fi
cp "$trial/Round$round.json" "$run/manifest.json"
for side in before after; do
    python3 -B "$trial/capture.py" "$run/manifest.json" "$side" --app "$run/$side.app"
done
replay_group() {
    local group="$1" suffix="$2" label="$3"
    mkdir -p "$run/$group"
    cp "$trial/Round${round}${suffix}.json" "$run/$group/manifest.json"
    for side in before after; do
        python3 -B "$trial/capture.py" "$run/$group/manifest.json" "$side" --app "$run/$side.app"
    done
    python3 -B "$trial/review.py" "$run/$group/manifest.json" --name "Highways · $label $round $(basename "$run")" | tee "$run/$group/url.txt"
}
if [[ "$round" == 06 ]]; then
    replay_group railway Stations "Train stations"
    replay_group harbour Ports "Port variations"
    replay_group terminal Terminals "Airport variations"
fi
if [[ "$round" -ge 5 ]]; then replay_group ends Approaches "District approaches"; fi
if [[ "$round" -ge 3 ]]; then replay_group follow Further "Further views"; fi
if [[ "$round" -ge 4 ]]; then replay_group field Airports Airports; fi
python3 -B "$trial/review.py" "$run/manifest.json" --name "Highways · Replay $round $(basename "$run")" | tee "$run/url.txt"
if [[ "$round" == 06 ]]; then python3 -B "$trial/gallery.py" "$run"; fi
echo "$run/review.html"
