---
title: "Undo and redo"
section: writing
order: 130
source: Model.swift
---

## What it is

The editor keeps an undo stack for the current post, including accepted inline AI edits.

## How it works

1. Focus the editor and press ⌘Z to undo. Press ⇧⌘Z to redo.
2. If you’ve typed since accepting a suggestion, undo those later edits first.
3. Switching articles clears the editor’s undo stack. Use ⇧⌘H to look for a saved revision instead.

## Why it’s helpful

You can try a rewrite and get your previous wording back.
