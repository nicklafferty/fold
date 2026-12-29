---
name: Fold
description: Native macOS Markdown editor for GitHub publishing
colors:
  primary: "#BBB3FF"
  canvas: "#1B1C22"
  rail: "#15161A"
  selection: "#2D2F3A"
  text: "#E9E8F0"
  secondary: "#ACADBD"
typography:
  title:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: 600
  manuscript:
    fontFamily: SF Mono
    fontSize: 15px
    fontWeight: 400
---
# Fold
## Overview
Operate and Read modes. Profound Inter on white, #18181a ink, #fafafa library, #e8e8e8 rules, #f1f1f1 selected rows. Native Mac commands. A narrow searchable library beside a centered manuscript. Keep metadata folded and show editorial marks only where the writer needs them. Use a manuscript proof's colored strokes and margin key for sentence feedback. One dark action opens review.

## Colors
Midnight uses lavender accents on charcoal. Amber plots identify missing incoming links. Teal towers represent linked posts. Use the lavender folded F for the app mark.

## Typography
Inter site names and titles. Native controls at 12 to 14 points. Midnight uses 15 point system monospace and 27 point semibold headings.

## Layout
Midnight library 239 points, chat 348 points. Topics spans the workspace.

## Shapes
Library corners 7 points, settings editors 8 points.

## Components
Use a 51 point toolbar with a 2 point active underline. Keep search above the library, branch details below. Use native menus, buttons and sheets.

## Writing styles
Paper uses a warm canvas, Georgia body, Baskerville headings and a rust accent. Studio uses Profound's white and gray palette and Inter. Midnight is the default and uses a charcoal background, monospaced manuscript and dense file list. The library and commands keep the same positions across styles. Long sentences get underlines, leaving fills for individual words.

## Action buttons

Use the inherited Fold secondary style for ordinary sheet actions and `.buttonStyle(.foldPrimary)` for the main action. Keep the purple `.foldMerge` for the GitHub handoff. Use `.foldMenu()` for dropdowns beside actions. These share a 30 pt minimum height, 11 pt horizontal padding and 7 pt corners. Keep toolbar icons, tabs, links and selectable rows lightweight. The visual suite covers the menu, Close, primary and disabled controls in Paper, Studio and Midnight.

Chat selection popovers use `ChatPicker` in Sources/ModelMenu.swift. Provider, model, effort and writing guidance share its header, rows, selected checkmark and keyboard handling. Capture each open picker as its own state in Tests/Visual/Capture.swift. A screenshot of a closed button cannot verify its menu.
