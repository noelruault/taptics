#!/bin/bash
# Puts Taptics.app into the given folder. Expects a finished `swift build -c release`.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="${1:?usage: scripts/bundle.sh <output folder>}/Taptics.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$root/.build/release/taptics" "$app/Contents/MacOS/taptics"
cp "$root/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$root/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"

# "-" is an ad-hoc signature, which needs no developer account.
codesign --force --sign "${SIGNING_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
