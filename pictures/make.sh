#!/bin/bash
# Draws the README's pictures again, into docs/, with sample numbers.
# It also leaves pictures of the other MacBook sizes in build/sizes.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -r "$out"' EXIT
mkdir -p docs build/sizes
cp Resources/panel.html "$out/"
swiftc -O -swift-version 5 $(ls Sources/*.swift | grep -v App.swift) pictures/main.swift -o "$out/pictures"
"$out/pictures" build/sizes
cp build/sizes/{bar,busy,fans,corner,panel,settings}.png docs/
