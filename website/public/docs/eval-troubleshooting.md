---
title: "Fix a disabled Send button or incomplete Eval"
section: evals
order: 60
source: Evals.swift
---

## What it is

A comparison needs a current passage, an instruction and at least two different models.

## How it works

1. Finish the current request, select text in the article body and press ⌘E. Check the instructions and models. Resolve any draft save error first.
2. Use Stop while waiting or Skip once the comparison is ready. If the draft changed, skip and select the passage again.
3. Fold excludes failed, unchanged or incomplete replies. If fewer than two usable rewrites remain, no vote is recorded. Try another model or a more specific instruction.

## Why it’s helpful

You can rerun an incomplete comparison without overwriting newer edits or counting a false win.
