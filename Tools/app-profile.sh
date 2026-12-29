#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
out=.build/app-profile
mkdir -p "$out"
sed '/^@main/,$d' Sources/App.swift > "$out/Desk.swift"
sources=()
for file in Sources/*.swift; do
  if [[ "$file" != Sources/App.swift ]]; then sources+=("$file"); fi
done
swiftc -O -whole-module-optimization "${sources[@]}" "$out/Desk.swift" Tools/AppProfile.swift -o "$out/profile"
/usr/bin/time -l "$out/profile"
