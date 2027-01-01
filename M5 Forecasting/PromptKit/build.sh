#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ "$(uname -m)" != arm64 ]; then echo "Build on an Apple Silicon Mac."; exit 1; fi
app=.build/PromptKit.app
mkdir -p "$app"/Contents/{MacOS,Resources} .build/AppIcon.iconset
if [ ! -f Resources/AppIcon.icns ] || [ Tools/Icon.swift -nt Resources/AppIcon.icns ]; then
    swiftc -module-cache-path .build/cache Tools/Icon.swift -o .build/draw-icon
    .build/draw-icon
    iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
fi
./Tools/build-model.sh
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
swiftc -O -whole-module-optimization -target arm64-apple-macosx13.3 -module-cache-path .build/cache Sources/*.swift -o "$app/Contents/MacOS/PromptKit"
# Sign outside any Desktop sync provider, which can continuously replace
# Finder metadata on the root of an .app bundle while codesign is running.
stage=$(mktemp -d "${TMPDIR:-/tmp}/promptkit-sign.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto --norsrc --noextattr --noacl "$app" "$stage/PromptKit.app"
codesign --force --sign "${PROMPTKIT_SIGN_IDENTITY:--}" "$stage/PromptKit.app"
codesign --verify --deep --strict "$stage/PromptKit.app"
ditto --norsrc --noextattr --noacl "$stage/PromptKit.app" "$app"
codesign --verify --deep "$app"
echo "Built $(pwd)/$app"
