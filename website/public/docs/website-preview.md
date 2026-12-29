---
title: "Build with a website template"
section: preview
order: 30
source: Website.swift
---

## What it is

Fold can build the current draft with the local template for two supported blog projects.

## How it works

1. Open a local checkout of nicklafferty.com and choose a post in content/blog/, or open Growth Circuit and choose a post in src/content/blog/. The first requires Hugo and the PaperMod theme. The second requires Node and the project’s installed Astro dependencies.
2. Open Preview and choose Build website. Fold builds a temporary copy using the repository version and your current draft. It can prepare the preview in the background for the default local checkouts.
3. Choose Rebuild to refresh or Markdown to return to the simpler preview. In Split the site build updates automatically.
4. Other repositories, including other Hugo and Astro sites, use Markdown preview. Projects downloaded by Fold from a GitHub URL also use Markdown preview.

## Why it’s helpful

You can check how the article fits the actual site layout before pushing it.
