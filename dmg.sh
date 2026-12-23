#!/bin/bash
# Builds the app and packs it into build/Notcharium-<version>.dmg, for a release on GitHub.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
version="$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$here/Info.plist")"
out="$(mktemp -d)"
trap 'rm -r "$out"' EXIT
chmod 755 "$out"   # it becomes the disk itself, which everyone must be able to read
"$here/build.sh" "$out" > /dev/null 2>&1
ln -s /Applications "$out/Applications"
mkdir -p "$here/build"
hdiutil create -quiet -ov -volname "Notcharium" -srcfolder "$out" -fs HFS+ -format UDZO "$here/build/Notcharium-$version.dmg"
echo "built build/Notcharium-$version.dmg"
