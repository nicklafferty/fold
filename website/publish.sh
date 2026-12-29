#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(gh release view -R nicklafferty/fold --json tagName --jq .tagName)
node release.mjs "${version#v}" --check
node check-screenshots.mjs
wrangler deploy
