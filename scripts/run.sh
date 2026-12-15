#!/bin/bash
set -uo pipefail

cd "$(dirname "$0")/.."
build_log="$(scripts/build.sh 2>&1)" || { echo "$build_log" >&2; exit 1; }
app="$PWD/.build/plaud-bridge.app"

work="$(mktemp -d)"
touch "$work/output" "$work/errors"
tail -n +1 -f "$work/output" &
tail_pid=$!
finish() {
  if [ ! -s "$work/exit" ] && [ -s "$work/pid" ]; then
    kill "$(cat "$work/pid")" 2>/dev/null
  fi
  kill "$tail_pid" 2>/dev/null
  wait "$tail_pid" 2>/dev/null
  rm -rf "$work"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

open -W -n --stdout "$work/output" --stderr "$work/errors" \
  --env "PLAUD_BRIDGE_EXIT_FILE=$work/exit" --env "PLAUD_BRIDGE_PID_FILE=$work/pid" \
  "$app" --args "$@" &
wait $!
sleep 0.3
cat "$work/errors" >&2
exit "$(cat "$work/exit" 2>/dev/null || echo 1)"
