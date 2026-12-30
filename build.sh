#!/bin/bash
set -eu
cd "$(dirname "$0")"
VERSION=${VERSION:-1.0.5}
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
if [[ -f website/previews.mjs ]]; then node website/previews.mjs --write; fi
if [[ -f website/docs.mjs ]]; then node website/docs.mjs; fi
export MACOSX_DEPLOYMENT_TARGET=26.0
app=Fold.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
cp Resources/* "$app/Resources/"
python3 scripts/package-google-client.py "$app/Resources"
cat > "$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Fold</string>
<key>CFBundleIdentifier</key><string>com.nicklafferty.Folio</string>
<key>CFBundleIconFile</key><string>Folio.icns</string>
<key>CFBundleName</key><string>Fold</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>${VERSION}</string>
<key>CFBundleVersion</key><string>${VERSION}</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc -module-cache-path /private/tmp/folio-mod -O -whole-module-optimization Sources/*.swift -o "$app/MacOS/Fold"
# Keep local symbols outside the distributed bundle for crash symbolication.
mkdir -p .build/symbols
cp "$app/MacOS/Fold" ".build/symbols/Fold-$VERSION"
xcrun strip -x "$app/MacOS/Fold"
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" Fold.app
codesign --verify --strict Fold.app
