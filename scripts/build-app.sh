#!/bin/bash
# Builds build/Smudge.app; --install also copies it to /Applications.
# Signed with your Apple Development certificate if you have one, so the Accessibility permission survives rebuilds.
# Without one it is signed locally, and macOS asks for the permission again after each rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Smudge
BIN=$(swift build -c release --show-bin-path)
APP=build/Smudge.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Smudge" "$APP/Contents/MacOS/"
cp -R "$BIN/Smudge_SmudgeCore.bundle" "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>me.turntbloke.smudge</string>
<key>CFBundleName</key><string>Smudge</string>
<key>CFBundleExecutable</key><string>Smudge</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
ID=${SMUDGE_SIGN_ID:-$(security find-identity -v -p codesigning | grep -o '"Apple Development[^"]*"' | head -1 | tr -d '"' || true)}
codesign --force --sign "${ID:--}" "$APP"
echo "built $PWD/$APP"
if [ "${1:-}" = "--install" ]; then ditto "$APP" /Applications/Smudge.app; echo "installed /Applications/Smudge.app"; fi
