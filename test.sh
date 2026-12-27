#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/Preview.app/Contents/{Resources,MacOS}
cp -c Resources/* build/Preview.app/Contents/Resources/
swiftc -swift-version 5 -O -module-cache-path build/swift-cache Sources/{Players,Sky,Dust}.swift Tests/main.swift -o build/Preview.app/Contents/MacOS/check
build/Preview.app/Contents/MacOS/check
