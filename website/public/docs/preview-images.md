---
title: "Check local images"
section: preview
order: 70
source: Editor.swift
---

## What it is

The built-in Markdown preview reads supported images from the site’s static or public folder.

## How it works

1. Check the site folder. Fold looks under static if it exists, otherwise public.
2. For a file at public/images/chart.png, use `![Chart](/images/chart.png)` in the draft. Open Split and check the result.
3. Use JPEG, PNG, WebP, GIF or AVIF. Markdown preview blocks remote image requests and paths outside the asset folder.

## Why it’s helpful

You can check the path and placement of an image without uploading it.
