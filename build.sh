#!/bin/bash
# Builds Nook.app next to this script. Run it with: open Nook.app
set -euo pipefail
cd "$(dirname "$0")"
A=Nook.app/Contents
mkdir -p "$A/MacOS"
cat > "$A/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Nook</string>
<key>CFBundleIdentifier</key><string>local.nook.app</string>
<key>CFBundleName</key><string>Nook</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
find Sources -name '*.swift' -print0 | xargs -0 xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -o "$A/MacOS/Nook"
codesign --force --sign - Nook.app
echo "Built $(pwd)/Nook.app"
