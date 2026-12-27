#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/modules
for target in render pack; do
    clang -O3 -fobjc-arc -fmodules -fmodules-cache-path=build/modules -framework Foundation -framework AVFoundation -framework Metal -framework CoreImage -framework CoreMedia -framework CoreVideo -framework CoreGraphics -framework ImageIO "Tools/$target.m" -o "build/$target"
done
