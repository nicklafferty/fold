---
title: "Find posts that need an update"
section: library
order: 80
source: Maintenance.swift
---

## What it is

Site maintenance checks the posts in the current library, including saved drafts. Fold builds a searchable index on your Mac the first time you open it. Later checks reuse unchanged files.

## How it works

1. Click the website name in the sidebar and choose Site maintenance, or find it with ⌘K. Select a Health count to see the posts behind it. Fold checks local paths against article URLs, common Astro, Next.js and Hugo page files, exact local rules in _redirects and simple Astro redirects. A matching route such as /newsletter/[slug] can still return a 404. Fold never requests the live page. Check custom routes and redirects before fixing an unresolved link.
2. Filter by topic, author, folder or text. Name the combination and choose Save filters. Smart folders remember the filters at the top, including age, and update when the library changes.
3. Open Freshness to see one square per post. Fold uses the later of the published and updated dates. Choose an age group to narrow the list or click a square to open the post.
4. Choose Check claims to review current offers, prices and phrases like “this year”. A percentage or dollar amount alone no longer triggers a flag. Fold can miss changes or flag a claim that still holds. If Decider is set up, ask it which type of claim needs attention. Check the source yourself. Mark checked hides the flag until the sampled text changes.
5. Open Topic overlap to compare words in titles and headings. Shared words suggest a possible overlap. Check whether both articles answer the same question.
6. Open Links and choose a destination. The side columns show posts linking in and out. Choose Suggest links to this post to preview links from the filtered posts. Fold needs a published destination with a known route or an explicit site-relative url field.
7. Open Calendar and drag a future post onto another future day in the month. Review the date change. Fold preserves the time and requires one supported publication date in the header. Your website handles scheduled publishing.
8. Health lists up to five posts by estimated impact. Lost clicks carry the most weight. Low click-through rates and searches in positions 4 to 10 also count. Without Google, start with unresolved links and older claims. Incoming links add weight to posts with issues. Future posts stay off this list. The labels explain the strongest signals. The order estimates where to look first, not how many clicks you’ll gain.

## Why it’s helpful

You can find older articles that need a second look and go straight to the draft. The index runs when you open Maintenance or choose Refresh.
