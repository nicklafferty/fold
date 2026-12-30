---
title: "Resolve a changed file on GitHub"
section: publish
order: 60
source: Publish.swift
---

## What it is

Fold stops a push when a selected file has changed since you started editing it.

## How it works

1. If GitHub changed while you were editing, Push opens a comparison automatically. If you already see Changed on GitHub beside a post, click Compare.
2. Compare GitHub on the left with your draft on the right. Choose Words to highlight changed wording or Git diff to compare numbered lines. Each choice applies to the whole post. Copy any text you want to combine manually.
3. Choose Keep my draft to review your draft against the newer GitHub version. Or choose Use GitHub version and confirm to replace your local text and remove the post from this request. You can recover the previous text in revision history.
4. Check the selected files and press ⌘Return to create the pull request when signed in with GitHub CLI. If the file changes again, Fold stops for another comparison.

To refresh the whole site, close Push and press ⌘R or click Refresh at the bottom of the sidebar. If a new post’s path is already taken, choose another path.

## Why it’s helpful

You can catch another writer’s edits before overwriting them on a review branch.
