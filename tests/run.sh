#!/bin/bash
# Builds and runs the tests: everything but the windows on screen.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -r "$out"' EXIT
swiftc -swift-version 5 $(ls Sources/*.swift | grep -v App.swift) tests/main.swift -o "$out/tests"
cp Resources/panel.html "$out/"
"$out/tests"
