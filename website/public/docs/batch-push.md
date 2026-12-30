---
title: "Batch posts into a pull request"
section: publish
order: 20
source: Publish.swift
---

## What it is

Push sends selected posts and approved images to a new review branch in one repository.

## How it works

1. Choose the website and press ⌘P. Expand a post to compare the original on the left with your draft on the right. Included image paths appear above the comparison.
2. Select the posts you want. Use Deselect all to start with an empty list. If a file changed on GitHub, click Compare to choose which version to keep.
3. Edit the suggested title and optional description. With GitHub CLI signed in, press ⌘Return or choose Create pull request.
4. Choose View & Merge on GitHub and check the changes before merging. Creating the request leaves your site’s default branch unchanged until merge.

## Why it’s helpful

You can send a related group of edits for review while leaving unrelated drafts and staged code alone.
