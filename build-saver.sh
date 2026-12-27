#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="build/月栖.saver/Contents"
mkdir -p "$root"/{MacOS,Resources} build/saver build/swift-cache
cp Saver/Info.plist "$root/"
cp -c Resources/{Sky.metal,moon.bin,terrain.bin,Luna.jpg} "$root/Resources/"
# The published package uses the app defaults. Import a local preset only on request.
if [[ "${1:-}" == "--current" ]]; then
python3 - "$root/Resources/Moon.json" <<'PY'
import json,os,plistlib,sys
from pathlib import Path
prefs=Path.home()/'Library/Preferences/local.lunanest.wallpaper.plist'
data=plistlib.loads(prefs.read_bytes()) if prefs.is_file() else {}
cfg=json.loads(data.get('adjustments',b'{}')).get('lunanest.moon',{})
Path(sys.argv[1]).write_text(json.dumps(cfg,allow_nan=False))
PY
else
    printf '{}\n' > "$root/Resources/Moon.json"
fi
for n in 1 2; do
    file=thumbnail
    if [[ "$n" = 2 ]]; then file=thumbnail@2x; fi
    sips -s format png -z $((90*n)) $((160*n)) Resources/Luna.jpg --out "$root/Resources/$file.png" >/dev/null
done
opts=(-swift-version 5 -target arm64-apple-macos14.0 -module-cache-path build/swift-cache)
swiftc "${opts[@]}" -parse-as-library -whole-module-optimization -O -module-name LunaNestSaver -emit-object Sources/{Dust,Sky}.swift Saver/MoonSaver.swift -o build/saver/Moon.o
swiftc "${opts[@]}" -Xlinker -bundle -framework ScreenSaver build/saver/Moon.o -o "$root/MacOS/LunaNestSaver"
codesign --force --sign - "$root/.."
codesign --verify --strict "$root/.."
file "$root/MacOS/LunaNestSaver"
