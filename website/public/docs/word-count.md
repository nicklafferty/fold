---
title: "Word count and reading time"
section: writing
order: 150
source: App.swift
---

## What it is

The footer shows the body’s word count and an estimated reading time when there’s room.

## How it works

1. Open a post and look at the bottom of the window. Pause briefly after typing for the count to update.
2. Fold counts whitespace-separated items in the body, including Markdown syntax. It excludes recognized front matter.
3. The estimate assumes 220 words per minute, rounded up to at least one minute. Widen the window if only the word count appears.

## Why it’s helpful

You can gauge the length of the article while you write.
