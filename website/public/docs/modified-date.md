---
title: "Automatic update dates"
section: writing
order: 110
source: ModifiedDate.swift
---

## What it is

Fold updates a blog post’s modification date on two sites with known date fields.

## How it works

1. Edit a blog post on nicklafferty.com or Growth Circuit and save. Fold updates lastmod on the first site and updatedDate on the second when it recognizes the header.
2. Open Source to verify the date. Fold uses today or the publication date, whichever is later. Undoing all substantive changes also removes the automatic date change.
3. For other sites or non-blog pages, maintain your site’s date field in Source.

## Why it’s helpful

Readers can see when the post changed while the original publish date stays intact.
