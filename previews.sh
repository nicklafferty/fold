#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
sed '/^@main/,$d' Sources/App.swift > "$temp/Desk.swift"
swiftc -module-cache-path /private/tmp/folio-mod Sources/{Assistant,Core,Editor,Highlights,Look,Model,Chat,Stream,Topics,Models,Prompt,Settings,Routing,Guidance,Repositories,Onboarding,Learning,Trials,Studio,Links,Creation,Website,Commands,Artwork,Decider,LocalReview,BlindReview}.swift "$temp/Desk.swift" Tests/Styles.swift -o "$temp/styles"
"$temp/styles"
