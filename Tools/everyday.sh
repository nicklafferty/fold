#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
out=$(mktemp -d .build/everyday.XXXXXXXX)
echo "Raw measurements in $out"
sw_vers
swiftc --version
sysctl machdep.cpu.brand_string hw.memsize
build() {
  local src=$1 bin=$2
  sed '/^@main/,$d' "$src/App.swift" > "$out/Desk.swift"
  sources=()
  for f in "$src"/*.swift; do [[ "$f" == "$src/App.swift" ]] || sources+=("$f"); done
  swiftc -O -whole-module-optimization -num-threads 6 "${sources[@]}" "$out/Desk.swift" Tools/Everyday.swift -o "$out/$bin"
}
base=${1:-b5f5070aff58ac2652075e70949945c3ae4be7de}
mkdir -p "$out/base"
git archive "$base" Sources | tar -x -C "$out/base"
build "$out/base/Sources" old
build Sources new
for which in old1 old2 new1 new2 new3 old3 new4 old4; do
  for size in typical large; do
    log="$out/$which-$size.txt"
    "$out/${which%?}" "$size" > "$log"
    python3 Tools/everyday.py "$log"
  done
done

for size in typical large; do
  for kind in old new; do
    python3 Tools/everyday.py "$out/$kind"?"-$size.txt"
  done
done
