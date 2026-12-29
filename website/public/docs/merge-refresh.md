---
title: "Refresh after a merge"
section: publish
order: 50
source: MergeRefresh.swift
---

## What it is

Fold checks pending requests when you return to the app and every minute while it is active.

## How it works

1. Merge on GitHub and switch back to Fold. Let the refresh finish or press ⌘R to fetch manually.
2. Fold recognizes the submitted text and keeps edits made after the push. Without GitHub CLI it relies on an exact text match.
3. If a reviewer edited the post or the check failed, open Changes and compare the versions. A closed, unmerged request does not publish the draft.

## Why it’s helpful

Your latest local work survives while Fold catches up with GitHub.
