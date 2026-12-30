#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
cp Resources/marked.min.js "$temp/"
swiftc -module-cache-path /private/tmp/folio-mod Sources/Core.swift Tests/Smoke.swift -o "$temp/smoke"
"$temp/smoke"
sed '/^@main/,$d' Sources/App.swift > "$temp/Desk.swift"
sources=()
for file in Sources/*.swift; do
  if [[ "$file" != Sources/App.swift ]]; then sources+=("$file"); fi
done
if [[ "${FOLD_TEST_RESTART:-0}" == 1 ]]; then
  swiftc -j 5 -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$temp/Desk.swift" Tests/UpdateRestart.swift -o "$temp/restart"
  "$temp/restart" "$temp/terminated"
  test -f "$temp/terminated"
  echo "Later dismissed and Restart Now terminated the test app"
  exit
fi
if [[ "${FOLD_LIVE_IMAGE:-0}" == 1 ]]; then
  swiftc -j 5 -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$temp/Desk.swift" Tests/LiveImage.swift -o "$temp/live-image"
  "$temp/live-image"
  exit
fi
if [[ "${FOLD_LIVE_EDITS:-0}" == 1 ]]; then
  swiftc -j 5 -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$temp/Desk.swift" Tests/LiveEdits.swift -o "$temp/live-edits"
  "$temp/live-edits"
  exit
fi
swiftc -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$temp/Desk.swift" Tests/Drafts.swift Tests/Flows.swift Tests/LocalReviewTests.swift Tests/MaintenanceTests.swift Tests/SocialTests.swift -o "$temp/drafts"
"$temp/drafts" "$@"
if [[ "${FOLIO_TEST_WEBSITES:-0}" == 1 ]]; then ./test-websites.sh; fi
