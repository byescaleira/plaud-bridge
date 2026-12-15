#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
identity="${PLAUD_BRIDGE_SIGN_IDENTITY:-}"
if [ -z "$identity" ]; then
  found="$(security find-identity -v -p codesigning \
    | awk '/"Apple Development: / && !seen[$2]++ { print $2 }')"
  if [ "$(printf '%s' "$found" | grep -c .)" -gt 1 ]; then
    echo "More than one Apple Development certificate was found." >&2
    echo "Set PLAUD_BRIDGE_SIGN_IDENTITY to the one to use. To see them, run:" >&2
    echo "security find-identity -v -p codesigning" >&2
    exit 1
  fi
  identity="$found"
fi
if [ -z "$identity" ]; then
  if security find-identity -p codesigning | grep -q '"Apple Development: '; then
    echo "An Apple Development certificate exists, but macOS does not accept it." >&2
    echo "It may have expired, or Apple's intermediate certificate may be missing." >&2
    echo "See \"The signature fails\" in README.md." >&2
    exit 1
  fi
  if [ -n "${PLAUD_BRIDGE_REQUIRE_CERTIFICATE:-}" ]; then
    echo "No Apple Development certificate was found. Create one in Xcode first:" >&2
    echo "Settings > Accounts > Manage Certificates > + > Apple Development." >&2
    exit 1
  fi
  echo "No Apple Development certificate was found. Using a local signature." >&2
  identity="-"
fi
if [ "$identity" = "-" ] && [ -n "${PLAUD_BRIDGE_REQUIRE_CERTIFICATE:-}" ]; then
  echo "Installing needs an Apple Development certificate, not a local signature." >&2
  echo "Unset PLAUD_BRIDGE_SIGN_IDENTITY and try again." >&2
  exit 1
fi

swift build -c release --product plaud-bridge -Xswiftc -warnings-as-errors
app=".build/plaud-bridge.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp App/Info.plist "$app/Contents/Info.plist"
cp -R App/*.lproj "$app/Contents/Resources/"
cp "$(swift build -c release --show-bin-path)/plaud-bridge" "$app/Contents/MacOS/plaud-bridge"
codesign --force --options runtime --sign "$identity" "$app"
echo "$app"
