#!/bin/bash
set -eu
cd "$(dirname "$0")"
if grep -nE '\.buttonStyle[[:space:]]*\([[:space:]]*\.(bordered(Prominent)?|automatic)[[:space:]]*\)' Sources/*.swift; then
  echo "Use FoldButton for action buttons. See Sources/Controls.swift." >&2
  exit 1
fi
envdir=.build/visual/python
if [[ ! -x "$envdir/bin/python" ]]; then python3 -m venv "$envdir"; fi
if ! "$envdir/bin/python" -c "import PIL,numpy" 2>/dev/null; then
  "$envdir/bin/python" -m pip install -r Tests/Visual/requirements.txt
fi
"$envdir/bin/python" Tests/Visual/test_compare.py
Tests/Visual/compile.sh
SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC .build/visual/capture
"$envdir/bin/python" Tests/Visual/visual.py "$@"
