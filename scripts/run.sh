#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
app="$PWD/.build/plaud-bridge.app"
[ -d "$app" ] || scripts/build.sh >&2

work="$(mktemp -d)"
touch "$work/output"
tail -n +1 -f "$work/output" &
tail_pid=$!
finish() {
  pkill -f "$app/Contents/MacOS/plaud-bridge" 2>/dev/null || true
  kill "$tail_pid" 2>/dev/null || true
  rm -rf "$work"
}
trap finish EXIT
trap 'exit 130' INT TERM

open -W -n --stdout "$work/output" --stderr "$work/output" \
  --env "PLAUD_BRIDGE_EXIT_FILE=$work/exit" "$app" --args "$@"
sleep 0.3
exit "$(cat "$work/exit" 2>/dev/null || echo 1)"
