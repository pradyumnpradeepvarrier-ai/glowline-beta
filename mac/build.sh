#!/bin/bash
set -e
cd "$(dirname "$0")"
pkill -x Glowline || true
APP="${APP:-/Applications/Glowline beta.app}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [ -n "$CI" ]; then
  for a in arm64 x86_64; do swiftc -O -parse-as-library -target $a-apple-macos13 *.swift -o /tmp/g-$a; done
  lipo -create /tmp/g-arm64 /tmp/g-x86_64 -output "$APP/Contents/MacOS/Glowline"
else
  swiftc -O -parse-as-library *.swift -o "$APP/Contents/MacOS/Glowline"
fi
cp Glowline.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Glowline</string>
<key>CFBundleIdentifier</key><string>local.glowline</string>
<key>CFBundleName</key><string>Glowline beta</string>
<key>CFBundleIconFile</key><string>Glowline</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Glowline reads the current song from Spotify or Music.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
[ -n "$CI" ] || open "$APP"
echo "Installed. Glowline is in your Applications folder."
