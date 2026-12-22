#!/bin/bash
# Draws the app's icon again: Resources/AppIcon.icns. Only needed after changing draw.swift.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(mktemp -d)"
trap 'rm -r "$out"' EXIT
mkdir "$out/AppIcon.iconset"
swiftc "$here/draw.swift" -o "$out/draw"
"$out/draw" "$out/AppIcon.iconset"
iconutil -c icns "$out/AppIcon.iconset" -o "$here/../Resources/AppIcon.icns"
echo "built Resources/AppIcon.icns"
