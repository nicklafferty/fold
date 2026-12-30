<p align="center"><img src="website/public/fold.png" width="72" alt=""></p>
<h1 align="center">Fold</h1>
<p align="center">
  A native Markdown editor for Mac that connects to GitHub.<br>
  Write a post, preview it on your site, and open a pull request.
</p>
<p align="center">
  <a href="https://license.writewithfold.com/">Buy Fold for Mac ($29 once)</a> · <strong><a href="https://github.com/nicklafferty/fold/releases/latest/download/Fold.zip">Try Fold free for 7 days on Mac</a></strong>
  · <a href="https://writewithfold.com">Website</a>
  · <a href="https://writewithfold.com/docs">Help center</a>
  · <a href="https://writewithfold.com/changelog">Changelog</a>
</p>

![Fold in Split view with a Markdown draft on the left and its website preview on the right](website/public/live-astro.png)

## From draft to pull request

1. **Connect a site.** On an Apple silicon Mac running macOS 26 or later, unzip Fold and drag it into Applications. Press **⇧⌘O** to add a GitHub repository or local checkout. Fold finds your Markdown files.
2. **Write and preview.** Press **⌘]** to see your site beside the draft. Press **⌘[** to return to writing. [Set up local previews](docs/guide.md#website-preview).
3. **Review and push.** Review flags filler and suggests internal links. The number on Push counts posts with unpushed edits. Press **⌘P** to choose posts from one site and review them together. Sign in with `gh auth login` to create the pull request in Fold, then merge on GitHub.

## Edit a passage with AI

Select a word, a line, or several paragraphs and press **⌘K**. Ask for a rewrite, then refine, reject, or accept it right in the draft. **⌘Z** undoes an accepted edit.

![An inline suggestion with removed words in red, new words in green, and controls to refine, reject or accept](website/public/inline-diff.png)

## Compare rewrites

Press **⌘E** to compare the current paragraph or a selection. Hide the model names for a blind comparison, then pick your favorite. To see which models you choose most often, press **⌘K** with nothing selected and open **Model scorecard**.

![Three rewrites of the same passage shown side by side with model names visible](website/public/evals.png)

AI is optional. Connect Codex, Claude, or Antigravity in **Settings → Models**. Each model you send a passage to counts toward your provider usage.

## Build from source

Use Xcode 26 or later on an Apple silicon Mac running macOS 26 or later.

```sh
git clone https://github.com/nicklafferty/fold.git
cd fold
./build.sh
open Fold.app
```

Local builds use ad hoc signing. The full integration suite expects the original site checkouts and writing files.

[Visual tests](docs/guide.md#visual-regression-tests) · [Review checks](docs/review-and-polish.md) · [Release guide](RELEASING.md)
