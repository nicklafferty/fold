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
2. Already use editorial OS on this Mac? Choose Use editorial OS login to read its saved Keychain login and skip to step 6. If the login expired, use a Google Desktop app client instead.
3. For a new client, select or create a Google Cloud project. Open [Google Search Console API](https://console.cloud.google.com/apis/library/searchconsole.googleapis.com) in that project and choose Enable.
4. In [Google Auth Platform](https://console.cloud.google.com/auth/overview), set up the app name, support email and audience. If your external app is in Testing, add your Google account under Audience → Test users. Under Data Access add the read-only Search Console scope ending in webmasters.readonly.
5. Open [Clients](https://console.cloud.google.com/auth/clients), choose Create client → Desktop app and download the JSON. In Fold choose Import Google client and select that file. Keep it out of your repo. Fold remembers the client in macOS Keychain. On another site on this Mac, choose Sign in with Google to reuse it.
6. For a new login, choose an account with access to the site in your browser and allow read-only access. Return to Fold. Choose the property that matches your site and click Load report. A domain property like sc-domain:example.com includes subdomains. A URL prefix like https://example.com/blog/ covers only that prefix.
7. Start with Lost clicks. Compare the previous period with the latest 90 days ending three days ago. Low CTR shows pages with at least 100 impressions and fewer than two clicks per 100 impressions. Select a matching URL to open its draft.
8. Ranks 4 to 10 shows queries with average positions in that range. Shared searches shows queries with at least five impressions each for two or more pages. Google can omit rows. Fold reads up to 25,000 rows per request and shows a sample of queries per page. Confirm large drops in Google before rewriting.
9. Choose Ask about results to share a sample with your AI provider. Check View data to send first. Google credentials stay on your Mac. After a reply, Prepare edits lets you preview changes to matching local posts.
10. If sign-in expires, disconnect the old report and sign in again. If the client was rejected, import a new Desktop app JSON. For an empty list or denied access, check the Google account, property permissions, API and test user list. If the browser times out, start sign-in again on the same Mac.
11. Opening Maintenance refreshes local reports older than 24 hours. Refresh requests fresh data. Disconnect removes this site’s report and Fold login. It leaves your reusable desktop client and any editorial OS login in Keychain.

## Why it’s helpful

You can start with posts that lost clicks or already show up for a promising query and decide which ones deserve an update.
