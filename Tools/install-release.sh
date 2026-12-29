#!/bin/bash
set -euo pipefail
version=${1:?Pass a release version without the v prefix}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $# -le 2 && ( $# -eq 1 || "$2" == --verify-only ) ]] || exit 2
dest="$HOME/Applications/Fold.app"
stage=$(mktemp -d)
cd "$stage"
gh release download "v$version" -R nicklafferty/fold -p Fold.zip -p SHA256SUMS
grep -E '^[0-9a-f]{64}  Fold\.zip$' SHA256SUMS | shasum -a 256 -c -
ditto -x -k Fold.zip .
bundle=com.nicklafferty.Folio
codesign --verify --strict -R="anchor apple generic and identifier \"$bundle\" and certificate leaf[subject.OU] = \"C3PA2MJ9D2\"" Fold.app
xcrun stapler validate Fold.app
spctl --assess --verbose --type execute Fold.app
[[ "$(plutil -extract CFBundleShortVersionString raw Fold.app/Contents/Info.plist)" == "$version" ]]
echo "Verified Fold $version in $stage"
if [[ ${2:-} == --verify-only ]]; then exit 0; fi

mkdir -p "$HOME/Applications"
backup=$(mktemp -d "$HOME/Applications/.fold-install.XXXXXXXX")
ditto Fold.app "$backup/Next.app"
if pgrep -x Fold >/dev/null; then
  swift -e 'import AppKit; for app in NSRunningApplication.runningApplications(withBundleIdentifier:"com.nicklafferty.Folio") { app.terminate() }'
  for n in {1..25}; do
    if ! pgrep -x Fold >/dev/null; then break; fi
    sleep 1
  done
  if pgrep -x Fold >/dev/null; then echo "Fold is still open. Installation stopped."; exit 1; fi
fi
if [[ -e "$dest" ]]; then
  mv "$dest" "$backup/Previous.app"
  echo "Previous version saved at $backup/Previous.app"
fi
if ! mv "$backup/Next.app" "$dest" || ! open "$dest"; then
  if [[ -e "$dest" ]]; then mv "$dest" "$backup/Failed.app"; fi
  if [[ -e "$backup/Previous.app" ]]; then mv "$backup/Previous.app" "$dest"; fi
  exit 1
fi
sleep 3
pgrep -x Fold | xargs -I{} ps -p {} -o comm= | grep -Fx "$dest/Contents/MacOS/Fold"
plutil -extract CFBundleShortVersionString raw "$dest/Contents/Info.plist"
