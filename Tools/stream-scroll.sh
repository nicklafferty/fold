#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
out=$(mktemp -d .build/stream-scroll.XXXXXXXX)
base=${1:-v0.7.5}
git archive "$base" Sources | tar -x -C "$out"
build() {
  local src=$1 name=$2
  shift 2
  sed '/^@main/,$d' "$src/App.swift" > "$out/Desk.swift"
  files=()
  for f in "$src"/*.swift; do [[ "$f" == "$src/App.swift" ]] || files+=("$f"); done
  swiftc -O -whole-module-optimization -num-threads 6 "$@" "${files[@]}" "$out/Desk.swift" Tools/StreamScroll.swift -o "$out/$name"
}
build "$out/Sources" before -D BASELINE
build Sources after
for name in before after after before; do
  echo "$name"
  "$out/$name"
done
