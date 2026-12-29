---
title: "Fix a missing provider or failed sign-in"
section: models
order: 20
source: ModelSetup.swift
---

## What it is

Fold checks installed tools and sign-in status in the background and remembers the results until you quit.

## How it works

1. Open Settings → Models and click Refresh after installing a tool or switching accounts.
2. If the check fails, open Setup guide and then choose Check again. Fold looks for codex, claude or agy in ~/.local/bin, /opt/homebrew/bin and /usr/local/bin.
3. If your provider is signed in but a model is missing, open the model list in chat and click Refresh models.

## Why it’s helpful

You can update a stale list without restarting Fold.
