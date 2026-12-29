#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
out=.build/visual
mkdir -p "$out"
cp Resources/*.svg Resources/marked.min.js "$out/"
sed '/^@main/,$d' Sources/App.swift > "$out/Desk.swift"
sources=()
for f in Sources/*.swift; do
  if [[ "$f" != Sources/App.swift ]]; then sources+=("$f"); fi
done
swiftc -D VISUAL_TESTS -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$out/Desk.swift" Tests/Visual/Capture.swift -o "$out/capture"
