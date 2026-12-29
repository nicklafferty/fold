---
title: "Choose a model for link suggestions"
section: links
order: 40
source: Links.swift
---

## What it is

Link paths can use your selected chat provider, Jev, Decider or an existing local server.

## How it works

1. In Suggest a link, choose your chat provider to send both titles, the destination path and description, and up to ten source passages.
2. Choose Jev to grade up to three candidates. Each request sends TypeSafe one source paragraph, both titles, the proposed words, destination path and description. Choose Decider for Mac to check candidates locally after enabling Local review.
3. For Local server, start an OpenAI-compatible server on 127.0.0.1 at port 8080 and enter its model ID. Fold does not install this model or switch to a cloud service if it fails.

## Why it’s helpful

You can choose how much of the source to share before requesting a suggestion.
