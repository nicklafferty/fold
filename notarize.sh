#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
codesign --verify --strict Fold.app
mkdir -p dist
submission=$(mktemp -d)
ditto -c -k --sequesterRsrc --keepParent Fold.app "$submission/Fold.zip"
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$submission/Fold.zip" --keychain-profile "$NOTARY_PROFILE" --wait
else
  xcrun notarytool submit "$submission/Fold.zip" --apple-id "$APPLE_ID" \
    --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD" --wait
fi
xcrun stapler staple Fold.app
xcrun stapler validate Fold.app
spctl --assess --type execute Fold.app
ditto -c -k --sequesterRsrc --keepParent Fold.app "$submission/stapled.zip"
mv "$submission/stapled.zip" dist/Fold.zip
(cd dist && shasum -a 256 Fold.zip > SHA256SUMS)
