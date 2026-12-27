#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
target="$(mktemp -d)/Folio.iconset"
mkdir -p "$target" Previews
swift -module-cache-path /private/tmp/folio-mod Tools/Icon.swift "$target"
iconutil -c icns "$target" -o Resources/Folio.icns
