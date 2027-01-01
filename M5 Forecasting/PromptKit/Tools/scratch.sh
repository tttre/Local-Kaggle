#!/bin/bash
# Self-contained scratchpad with no file save, networking or submit action.
set -eu
cd "$(dirname "$0")/.."
app=.build/PromptKitScratch.app
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>PromptKitScratch</string>
<key>CFBundleIdentifier</key><string>local.promptkit.scratch</string>
<key>CFBundleName</key><string>PromptKitScratch</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
swiftc -target arm64-apple-macosx13.3 -module-cache-path .build/cache Tests/Disposable.swift -o "$app/Contents/MacOS/PromptKitScratch"
open "$app"
