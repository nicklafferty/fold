---
title: "Keep the original image dimensions"
section: images
order: 40
source: ImageEdit.swift
---

## What it is

Fold requests the original pixel dimensions and checks the returned image before applying a replacement.

## How it works

1. Check the size displayed in Edit image with Codex. The original can be up to 24 megapixels and 16,384 pixels on either side.
2. If the proportions match, Fold resizes the result to the original dimensions. If the proportions differ, retry the edit. A JPEG uses a white background for transparent areas.
3. Inspect small text before applying. Matching the output size cannot restore missing detail.

## Why it’s helpful

The replacement fits the same space without stretching the chart or cropping its edges.
