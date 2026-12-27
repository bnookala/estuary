#!/bin/zsh
# Start a per-login review session on this Mac, then open the latest round.
set -eu
cd "${0:A:h}/../.."
root="$PWD/.native/reviews"
url="http://127.0.0.1:8786/"
if [[ ! -f "$root/reviews.sqlite" ]]; then
  echo 'Register a camera comparison first. See tools/review/README.md.'
  exit 1
fi
if ! /usr/bin/curl --connect-timeout 1 --max-time 3 -fsS "${url}api/state" >/dev/null 2>&1; then
  python="$(command -v python3)"
  /bin/launchctl submit -l local.estuary.review -o "$root/server.log" -e "$root/server-error.log" -- \
    "$python" "$PWD/tools/review/live.py" serve --port 8786
  for i in {1..50}; do
    if /usr/bin/curl --connect-timeout 1 --max-time 3 -fsS "${url}api/state" >/dev/null 2>&1; then break; fi
    sleep 0.1
  done
fi
/usr/bin/curl --connect-timeout 1 --max-time 3 -fsS "${url}api/state" >/dev/null || { echo "Server log in $root/server-error.log"; exit 1; }
open "$url"
