---
title: "Automatic update dates"
section: writing
order: 110
source: ModifiedDate.swift
---

## What it is

Fold recognizes modification dates from the front matter of blog posts.

## How it works

1. Save a changed post in the blog folder. Fold uses lastmod for a lastmod header or a TOML date, and updatedDate for YAML publishDate or updatedDate.
2. Check Source. Fold uses today or the publication date, whichever is later. It skips ambiguous or unfamiliar headers and section indexes.

## Why it’s helpful

You can keep supported dates current as you edit.
