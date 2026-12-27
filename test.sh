#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
swiftc -module-cache-path /private/tmp/folio-mod Sources/Core.swift Tests/Smoke.swift -o "$temp/smoke"
"$temp/smoke"
sed '/^@main/,$d' Sources/App.swift > "$temp/Desk.swift"
sources=()
for file in Sources/*.swift; do
  if [[ "$file" != Sources/App.swift ]]; then sources+=("$file"); fi
done
swiftc -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$temp/Desk.swift" Tests/Drafts.swift Tests/Flows.swift Tests/LocalReviewTests.swift -o "$temp/drafts"
"$temp/drafts" "$@"
if [[ "${FOLIO_TEST_WEBSITES:-0}" == 1 ]]; then ./test-websites.sh; fi
