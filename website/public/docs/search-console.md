---
title: "Find opportunities in Google Search Console"
section: library
order: 82
source: PerformanceView.swift
---

## What it is

Search Console compares 90 days of Google web search clicks with the previous 90 days. You can use all the local maintenance checks without connecting Google.

## How it works

1. Press ⌘K, choose Site maintenance and open Search Console. Enter your exact property, such as sc-domain:example.com or https://example.com/.
2. Choose a Google desktop OAuth client JSON file from a project with the Search Console API enabled. In your browser, sign in with an account that can read that property. Fold requests read-only access and saves its login in macOS Keychain. If you already use editorial OS on this Mac, you can choose its local login instead.
3. Open Lost clicks to see the biggest declines first. Low CTR lists pages with at least 100 impressions and fewer than two clicks per 100 impressions. Click a matching URL to open the draft.
4. Ranks 4 to 10 shows queries near the top of the results. Shared searches shows queries with at least five impressions for each of two or more pages. Google can omit queries. Fold reads up to 25,000 rows per report and shows a sample of queries per page.
5. Fold leaves out the latest three days and caches results locally. Opening Maintenance refreshes reports older than 24 hours. Choose Disconnect to stop checks and remove the local report and Fold login. The shared editorial OS login stays in Keychain.

## Why it’s helpful

You can start with posts that lost clicks or already show up for a promising query and decide which ones deserve an update.
