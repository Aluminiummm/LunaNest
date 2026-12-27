#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/modules
if [[ ! -f Resources/terrain.bin || ! -f Resources/moon.bin ]]; then
 clang -fobjc-arc -O3 -fmodules -fmodules-cache-path=build/modules -framework Foundation -framework CoreGraphics -framework ImageIO prepare.m -o build/prepare
 build/prepare
fi
app="build/月栖.app/Contents"
mkdir -p "$app"/{MacOS,Resources}
cp Info.plist "$app/"
cp -c Resources/* "$app/Resources/"
swiftc -swift-version 5 -target arm64-apple-macos14.0 -module-cache-path build/swift-cache -O -whole-module-optimization Sources/*.swift -o "$app/MacOS/LunaNest"
codesign --force --sign - --identifier local.lunanest.wallpaper "$app/.."
codesign --verify --strict "$app/.."
