#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${FOLD_IMAGE_TOUR:?Provide a sanitized chart fixture folder with before.png and after.jpg}"
test -s .build/article.md
Tests/Visual/compile.sh
export SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC
marker=$(mktemp .build/retina-start.XXXXXX)
.build/visual/capture --retina
.build/visual/capture --retina --tour
for pair in evals:evals chat-images:chat-images focus-diff:inline-diff chat-quote:fold-editor live-astro:live-astro focus-write:write-highlights voice-results:voice-results library-working:library git-history:history git-confirm:push git-edits:polish site-picker:site-picker; do
  [[ ".build/retina/${pair%:*}.png" -nt "$marker" ]] || { echo "Missing fresh capture for $pair" >&2; exit 1; }
  cp ".build/retina/${pair%:*}.png" "website/public/${pair#*:}.png"
done
node website/check-screenshots.mjs
