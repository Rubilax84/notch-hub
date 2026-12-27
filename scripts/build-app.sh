#!/bin/bash
# Builds dist/NotchHub.app. The signature is ad hoc: good for this Mac, not for giving away.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product NotchHub
app=dist/NotchHub.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/NotchHub" "$app/Contents/MacOS/"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.rubilax84.notchhub</string>
<key>CFBundleName</key><string>Notch Hub</string>
<key>CFBundleExecutable</key><string>NotchHub</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
<key>LSMultipleInstancesProhibited</key><true/>
</dict></plist>
P
codesign --force --sign - "$app"
echo "$app"
