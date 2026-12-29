---
title: "Open a private repository"
section: start
order: 60
source: Repositories.swift
---

## What it is

Fold uses your Mac’s Git credentials to read private content.

## How it works

1. Open Private repo? and follow Get GitHub CLI if you need it.
2. Run `gh auth login` in Terminal. Choose the account with access, finish sign-in and try again. You can also choose a local project with working Git access.
3. If GitHub says the project is missing, confirm the owner and repository name and check that the account can read the project. Publishing also requires write access and a Git identity.

## Why it’s helpful

You can open restricted writing without pasting a GitHub token into a draft.
