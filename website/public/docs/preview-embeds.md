---
title: "Preview X posts and YouTube videos"
section: preview
order: 35
source: EmbedPreview.swift
---

## What it is

Embeds opens an X post or YouTube video from your draft in a separate viewer inside Fold.

## How it works

1. In Write or Split, place the cursor where the embed belongs, press ⌘K and search for “embed”. On supported Hugo sites, choose Embed tweet or Embed YouTube video, paste the HTTPS link and press Return to insert the shortcode. If the command is missing, you can still put the URL in your article to preview it. Fold also recognizes Hugo’s tweet, x, youtube and youtube-clip shortcodes. On a Hugo 0.127 site, use `{{< tweet user="davidsenra" id="2137652617824305626" >}}` on its own line to embed that post.
2. Open Split with ⌘] or choose Preview. Click Embeds and pick an item. If a Hugo preview shows only the tweet text and a media link, click View media on X below the tweet to check the attachment. YouTube clips keep their start time. If a video won’t play, follow the link below the player.
3. Opening the viewer contacts the selected provider using the media ID. The article stays outside the viewer. A website build can also fetch embed data, depending on its template.
4. Choose All embeds to try another item or Done to return to your article. A plain link stays a link in your Markdown. Your website decides how it appears after publishing.

## Why it’s helpful

You can check which clip you linked and where it starts without leaving your draft.
