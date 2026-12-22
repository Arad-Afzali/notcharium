#!/bin/bash
# Builds "Terrarium Notch.app" with Xcode's command line tools; no other libraries.
#   ./build.sh [folder]     (build/ when no folder is given)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
app="${1:-$here/build}/Terrarium Notch.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$here/Info.plist" "$app/Contents/Info.plist"
cp "$here/Resources/panel.html" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" "$here"/Sources/*.swift -o "$app/Contents/MacOS/TerrariumNotch"
codesign --force --sign - "$app"
echo "built $app"
