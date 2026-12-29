---
title: "Find opportunities in Google Search Console"
section: library
order: 82
source: PerformanceView.swift
---

## What it is

Search Console compares 90 days of Google web search clicks with the previous 90 days. You can use all the local maintenance checks without connecting Google.

## How it works

1. Open a post, clear any selection and press ⌘K. Type “Search Console” and press Return. You can also click the site name, choose Site maintenance and open Search Console.
2. Choose Sign in with Google once for all your repos. If you already connected Google on another site, choose Add property. In your browser, choose an account that can see the site and allow read-only access. To use a different browser, click Copy sign-in link in Fold and paste it on this Mac within three minutes. If the link expires, start again.
3. Return to Fold, choose the Google property and the destination repository, then click Connect property. You can pick any connected repo. A domain property like sc-domain:example.com includes subdomains. A URL prefix like https://example.com/blog/ covers only that prefix.
4. Start with Lost clicks. Compare the previous period with the latest 90 days ending three days ago. Low CTR shows pages with at least 100 impressions and fewer than two clicks per 100 impressions. Click a linked title to open its draft. Turn on In library to hide pages without a matching post. Search by title or URL to check any page in the report.
5. Ranks 4 to 10 shows queries with average positions in that range. Shared searches shows queries with at least five impressions each for two or more pages. Google can omit rows. Fold reads up to 25,000 rows per request and shows a sample of queries per page. Confirm large drops in Google before rewriting.
6. Choose Ask about results to share a sample with your AI provider. Check View data to send first. Google credentials stay on your Mac. After a reply, Prepare edits lets you preview changes to matching local posts.
7. Missing a property? Check that the same account can see it in Search Console. If sign-in expires, disconnect and sign in again. Other sign-in options lets you import your own Google Desktop app client or use an existing editorial OS login on this Mac.
8. Choose another property and repo on the same screen to keep connecting sites. Click Finish when you’re done. For a different login, open the three-dot menu and choose Add another Google account. Switch reports using the property name. Fold keeps each report separate so overlapping properties never double-count clicks.
9. Opening Maintenance refreshes the active report if it’s more than 24 hours old. Use the three-dot menu to refresh it yourself or disconnect just that property. Other properties stay connected. Fold keeps any imported desktop client and editorial OS login in Keychain.

10. Open Repo connections to see the saved properties for each site. Active marks the one used to rank posts. Choose Add property here to connect any repo. The new property becomes active for the repo you select. Other repos keep their reports. The assignment stays on this Mac.
11. Google sign-in with Fold’s built-in client is limited to approved testers during setup. If Google blocks access, use Other sign-in options and import a Desktop app client from your own Google Cloud project with the Search Console API enabled.

## Why it’s helpful

You can start with posts that lost clicks or already show up for a promising query and decide which ones deserve an update.
