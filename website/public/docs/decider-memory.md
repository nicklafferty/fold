---
title: "Decider memory and idle quit"
section: local-tools
order: 20
source: Decider.swift
---

## What it is

The bottom bar shows when Decider is running, how much memory it uses and when it will quit if idle.

## How it works

1. Hover over the waveform for details. During a check Fold shows Reviewing when space allows. It slows requests when memory gets tight and can stop a check if pressure becomes critical.
2. At the default port 8080, open Settings → Optional tools → Local review → Connection options and turn on Quit Decider when idle. Fold waits five minutes normally or 60 seconds under memory pressure.
3. The countdown applies only when Fold launched Decider. Fold can reopen it for the next check on the default port. Leave idle quit off if other apps share Decider.

## Why it’s helpful

You can reclaim memory between reviews and see whether a check is still running.
