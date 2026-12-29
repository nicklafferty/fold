#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
target="$(mktemp -d)/Folio.iconset"
mkdir -p "$target" Previews
cat Sources/FoldIcon.swift Tools/Icon.swift > "$(dirname "$target")/main.swift"
swift -module-cache-path /private/tmp/folio-mod "$(dirname "$target")/main.swift" "$target"
iconutil -c icns "$target" -o Resources/Folio.icns
