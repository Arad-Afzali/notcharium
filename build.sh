#!/bin/bash
# Builds "Notcharium.app" with Xcode's command line tools; no other libraries.
#   ./build.sh [folder]     (build/ when no folder is given)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
app="${1:-$here/build}/Notcharium.app"
rm -rf "$app"   # a new folder each time: written into the old one, macOS keeps the old signature in mind
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$here/Info.plist" "$app/Contents/Info.plist"
cp "$here/Resources/panel.html" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" "$here"/Sources/*.swift -o "$app/Contents/MacOS/Notcharium"
# Without a developer account the signature names only this exact build, and macOS would refuse
# "start at login" for the next one. So it says what stays the same: the app's name.
id="$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$here/Info.plist")"
codesign --force --sign - --requirements "=designated => identifier \"$id\"" "$app"
echo "built $app"
