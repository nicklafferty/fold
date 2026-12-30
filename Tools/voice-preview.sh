#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
out=.build/voice-preview
mkdir -p "$out"
cp Resources/*.svg Resources/marked.min.js "$out/"
sed '/^@main/,$d' Sources/App.swift > "$out/Desk.swift"
sources=()
for f in Sources/*.swift; do
  if [[ "$f" != Sources/App.swift ]]; then sources+=("$f"); fi
done
swiftc -j 5 -D VISUAL_TESTS -D VOICE_FIXTURES -module-cache-path /private/tmp/folio-mod "${sources[@]}" "$out/Desk.swift" Tests/VoicePreview.swift -o "$out/voice-check"
"$out/voice-check"
