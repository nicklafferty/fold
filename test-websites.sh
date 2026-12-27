#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
cp Resources/marked.min.js "$temp/"
sed '/^@main/,$d' Sources/App.swift > "$temp/Desk.swift"
sources=()
for file in Sources/*.swift; do
  if [[ "$file" != Sources/App.swift ]]; then sources+=("$file"); fi
done
swiftc -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$temp/Desk.swift" Tests/Websites.swift -o "$temp/websites"
"$temp/websites"
