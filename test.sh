#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
swiftc -module-cache-path /private/tmp/folio-mod Sources/Core.swift Tests/Smoke.swift -o "$temp/smoke"
"$temp/smoke"
swiftc -module-cache-path /private/tmp/folio-mod Sources/{Core,Editor,Model,Look,Chat,Stream,Topics,Models,Prompt,Settings,Routing,Guidance,Repositories,Onboarding,Learning,Trials,Studio,Links,Creation,Website,Commands,Artwork}.swift Tests/Drafts.swift Tests/Flows.swift -o "$temp/drafts"
"$temp/drafts" "$@"
if [[ "${FOLIO_TEST_WEBSITES:-0}" == 1 ]]; then ./test-websites.sh; fi
