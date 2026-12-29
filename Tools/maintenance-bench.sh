#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
sed '/^@main/,$d' Sources/App.swift > "$dir/Desk.swift"
files=()
for f in Sources/*.swift; do
  if [[ $f != Sources/App.swift ]]; then files+=("$f"); fi
done
swiftc -j 6 -O -module-cache-path /private/tmp/folio-mod "${files[@]}" "$dir/Desk.swift" Tests/MaintenanceBench.swift -o "$dir/bench"
"$dir/bench"
