---
title: "Decider memory and idle quit"
section: local-tools
order: 20
source: Decider.swift
---

## What it is

Fold can stop a local Decider process between checks.

## How it works

1. In Settings → Optional tools → Local review → Connection options, enable Quit Decider when idle.
2. Fold waits five minutes normally or 60 seconds under memory pressure. This applies when Fold launched Decider on port 8080. Leave it off if other apps share Decider.

## Why it’s helpful

This frees memory between reviews.
