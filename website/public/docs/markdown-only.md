---
title: "Fix a missing image attachment"
section: images
order: 20
source: ChatImages.swift
---

## What it is

Markdown only means Fold can share the text and path but could not attach the picture.

## How it works

1. Check for a PNG, JPEG, WebP or GIF in the post folder or the site’s static or public files. Use a relative path or a path starting with /. Fold does not download remote files.
2. For a file in Git, check that the image is committed in the version Fold opened and no larger than 16 MB. Fold also checks for pending draft artwork.
3. Try quoting fewer images. Fold checks the first 12 distinct image paths and attaches up to four pictures. It sends a resized PNG preview of the first frame, so GIF animation is lost.

## Why it’s helpful

You can tell whether the model saw the chart itself or only read its description.
