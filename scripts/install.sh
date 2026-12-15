#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
name="plaud-bridge"
bundle_id="com.byescaleira.plaud-bridge"
target="/Applications/$name.app"
program="$target/Contents/MacOS/$name"

copies() {
  ps -axo pid=,comm= | awk -v path="$program" -v name="/$name" -v want="$1" '
    { pid = $1; sub(/^ *[0-9]+ /, "") }
    $0 == path { if (want == "installed") print pid; next }
    substr($0, length($0) - length(name) + 1) == name { if (want == "other") print pid }'
}

if [ -e "$target" ]; then
  found="$(defaults read "$target/Contents/Info" CFBundleIdentifier 2>/dev/null || true)"
  if [ "$found" != "$bundle_id" ]; then
    echo "$target is a different app. Nothing was changed." >&2
    exit 1
  fi
fi
if [ -n "$(copies other)" ]; then
  echo "plaud-bridge is running in a terminal. Stop it with Control-C and try again." >&2
  exit 1
fi

PLAUD_BRIDGE_REQUIRE_CERTIFICATE=1 scripts/build.sh
codesign --verify --strict ".build/$name.app"

staged="$(mktemp -d "/Applications/.$name.XXXXXX")"
trap 'rm -rf "$staged"' EXIT
ditto ".build/$name.app" "$staged/$name.app"

for pid in $(copies installed); do
  kill "$pid"
  for _ in $(seq 50); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  if kill -0 "$pid" 2>/dev/null; then
    echo "The installed copy did not stop. Quit it from the menu bar and try again." >&2
    exit 1
  fi
done

rm -rf "$target"
mv "$staged/$name.app" "$target"
open "$target"
echo "Installed in $target. Look for its icon in the menu bar."
