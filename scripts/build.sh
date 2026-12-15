#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
swift build -c release --product plaud-bridge -Xswiftc -warnings-as-errors
app=".build/plaud-bridge.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp App/Info.plist "$app/Contents/Info.plist"
cp "$(swift build -c release --show-bin-path)/plaud-bridge" "$app/Contents/MacOS/plaud-bridge"
codesign --force --options runtime --sign - "$app"
echo "$app"
