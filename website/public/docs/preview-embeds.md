---
title: "Preview X posts and YouTube videos"
section: preview
order: 35
source: EmbedPreview.swift
---

## What it is

Embeds opens an X post or YouTube video from your draft in a separate viewer inside Fold.

## How it works

1. Put the post or video URL in your article. Fold also recognizes Hugo’s tweet, x, youtube and youtube-clip shortcodes. On a Hugo 0.127 site, use `{{< tweet user="davidsenra" id="2137652617824305626" >}}` on its own line to embed that post.
2. Open Split with ⌘] or choose Preview. Click Embeds and pick an item. In a Hugo site preview, you can also click View media on X below a tweet. YouTube clips keep their start time. If a video won’t play, follow the link below the player.
3. Opening the viewer contacts the selected provider using the media ID. The article stays outside the viewer. A website build can also fetch embed data, depending on its template.
4. Choose All embeds to try another item or Done to return to your article. A plain link stays a link in your Markdown. Your website decides how it appears after publishing.

## Why it’s helpful

You can check which clip you linked and where it starts without leaving your draft.
