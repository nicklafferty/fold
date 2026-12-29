---
title: "Connect a site by URL"
section: start
order: 50
source: Repositories.swift
---

## What it is

Fold can download the content of a GitHub.com repository for you.

## How it works

1. In setup, paste the GitHub URL or owner/repository and press Return. Use ⇧⌘O to add another site later.
2. A file or folder URL identifies the repository. Fold still opens its default branch. Choose the folders in the next step.
3. If Git is missing, run `xcode-select --install` in Terminal and retry after installation.
4. Fold stores a small Git cache under ~/Library/Application Support/Folio/Repositories. Canceling setup can leave this cache on disk.

## Why it’s helpful

You can open a blog without setting up a full working copy first.
