# Fold user guide

[Back to Fold](../README.md) · [Publishing](#publishing) · [Website preview](#website-preview) · [Assisted editing](#assisted-editing) · [Visual tests](#visual-regression-tests)

## Writing

On first launch, press Return and select **Start writing without GitHub** for a blank **Get Started** draft in **On My Mac**. Fold saves local drafts in its application data. Use ⇧⌘O to add a website later. Connecting a site leaves local drafts in their own library.

Select **Choose local folder** to open a GitHub project. You can choose a folder inside the project or pick from projects directly inside a parent folder. Alternatively, paste a GitHub repository, folder or file URL and press Return. Fold reads the repository’s default branch. Fold checks the repository for framework configuration files. Confirm the suggested content folders or adjust them with **Change folders**.

Press ⌘K to explore the command palette. You can search for a post by title or URL and choose it to open after setup. Commands in the tour advance to the next lesson without running. Press ⌘K again with the sample line selected to try an inline edit in Split. Then press ⌘E to compare three sample rewrites. Turn on Blind comparison to hide the model names until you pick your favorite. These examples use no AI requests. Review which chat providers are signed in, then optionally set up Decider, Jev or a voice profile. Fold stays in setup until you choose **Open editor** on the final screen.

Fold edits Markdown files directly. It recognizes common blog and docs folders, including Jekyll’s dated posts, Hugo and Gatsby bundles, and Next.js MDX routes. New drafts follow the first saved example in the group for file extensions and nested entry filenames. Check your project’s required front matter in Source before pushing. Generic previews render Markdown. They do not execute JSX or install dependencies.

Use ⇧⌘O to connect a GitHub.com URL, owner/repo or existing GitHub checkout. The two original sites migrate when their local origins match. Fold uses system Git, existing credentials and optionally GitHub CLI. For private access sign in with gh auth login or choose an authenticated checkout. Pushing requires write access and a Git identity.

Fold scans the default branch for UTF-8 .md, .mdx and .markdown files. Review detected groups before loading. A URL creates a shallow repository cache without a working tree under ~/Library/Application Support/Folio/Repositories. Cached content remains on disk even if you cancel. Select an existing checkout for local image previews. Uncommitted work stays separate. Use ⌘R to refresh. Reconnect to change the folder selection.

Press ⌘K with no selection and type part of a title, a URL slug or a full article URL. Use ↑ and ↓ to choose a result and Return to open it. Fold searches connected repositories and saves the current draft before switching. With a selection, ⌘K still quotes the passage in chat.

Use ⌘0 to browse all connected sites, or ⌘1 through ⌘9 to switch sites in picker order. Purple badges count posts with unpushed changes. Push always reviews one repository at a time.

Choose recent samples in the same format by the same author. The optional profile measures approximate English sentence lengths, paragraph lengths, questions, numbers and pronoun use on this Mac. Edit the text before saving. Rebuild from File → Build Voice Profile. Enable sharing separately for Voice, Polish and Social.

Write folds YAML and TOML metadata. Change the title and metadata in Source. Highlights flag sentences of 25+ words, possible passive voice, adverbs and filler using local heuristics. ⌘B hides the library. Preview renders Markdown with local raster images from the checkout's static or public folder. Remote assets are blocked. Use Option and the left or right arrow to move by word, Command to move to a line boundary, and Shift to extend the selection. Reduce Motion disables the brief caret glide.

### Highlights

Open Writing Settings (⌘,) → Highlights, right-click Highlights in the editor footer, or search for “palette” with ⌘K. Toggle long sentences, passive voice, adverbs and filler independently. Select Fold, [Snowy Timber](https://x.com/MrPugo/status/2136507267704877274), [Beach Umbrella](https://x.com/MrPugo/status/2134695327525642584), Twilight or Citrus. The two linked palettes adapt four colors each from MrPugo’s examples.

Click a color to customize it. Changes apply immediately across your sites on this Mac. Switching palettes keeps hidden categories off and remembers your last custom palette. Restore defaults clears that palette and turns all four categories back on. The footer button hides or shows highlights together.

### New posts

Press ⌘N to pick a format, a filename and a starting point. Blank and Outline stay entirely local. AI draft prepares an editable request in chat using your voice settings. Choose the provider and send when ready. Review the proposed body before applying. Fold creates a local draft with TOML for nicklafferty.com and YAML for Growth Circuit. Other repositories use basic metadata based on the selected folder. Check Source before pushing. New posts are ready to publish when merged, including Hugo’s `draft = false`. Push creates a review branch and refuses to replace an existing file.

### Website preview

Use ⌘[ for Write and ⌘] for Split. With no selection, press ⌘K and search for Open Write, Open Split or Keyboard shortcuts. Settings → Shortcuts lists the keys by action. The ellipsis button opens Source, Preview, Topics and Changes. These actions are also available through ⌘K.

Choose Split for writing on the left and a resizable live page on the right. Fold starts a local build in the background when it opens a blog post in the two original trusted local checkouts. It prepares one WebKit view and reuses it on entry to Split. Opening Split during warmup joins that build. While writing outside Split it waits 1.35 seconds after edits before updating the cached page.

Select text in the editor to highlight the corresponding passage in the preview. Fold uses nearby words to distinguish repeated phrases and skips ambiguous matches. The preview can follow an offscreen selection when scroll sync is on. Plain text edits appear immediately when the original line matches one rendered text run. Formatting changes and other edits appear with the next render.

The chain button beside the width controls toggles one-way scroll sync and saves the preference on this Mac. Reconnecting immediately aligns the preview to the editor. Fold matches unique paragraph and heading text, interpolating between matches. Where those are missing it uses relative progress. Website headers, images, shortcodes and footers can make alignment approximate.

Growth Circuit posts with the River layout show an editable subheading below the title in Write and Split. This updates the description in front matter.

On the two supported blogs, Fold builds automatically 650 ms after typing stops. It reuses the prepared checkout and keeps the previous page visible while building. A failed rebuild keeps the last good page and shows a warning with details. Use the refresh arrow to retry. Write closes the preview. Other content uses the lightweight Markdown renderer.

For a standalone preview choose More → Preview → Build website, then choose a window or phone width. Only run builds for repositories you trust. This executes local project code using the cached default branch plus the current draft in a temporary directory. Uncommitted checkout files are excluded. Use ⌘R first to fetch updates. Hugo needs the local PaperMod submodule and Hugo extended. It renders one page with other articles reduced to metadata. Astro uses the checkout’s installed Node dependencies and renders the blog template without Cloudflare middleware. The embedded page disables scripts and remote assets. Dynamic widgets and external images may differ from production. Other folders retain Markdown preview.

Drafts autosave after a short pause under ~/Library/Application Support/Folio. ⌘S, changing views and leaving a post capture revisions. Click the clock or press ⇧⌘H to open revision history. Select a save and use **Words** to see the changed phrases, **Git diff** for numbered additions and deletions with context or **Full text** to read the saved version. **Restore** lets you choose the draft before or after that save. Voice tools live in the history menu (•••). Revisions contain complete before and after text, stored locally until removed. Voice.md collects up to 30 recent human rewrite examples and repeated short substitutions. It is regenerated on save. Restore and AI revisions are excluded.

## Learn from edits

Use ⇧⌘H and choose Learn from edits. Fold combines consecutive manual checkpoints while the same post stays open. Old revisions remain separate. The analysis offers up to 40 recent cuts and rewrites for this site. It strips recognized front matter, excludes direct AI and restore revisions, and shows up to 600 characters per side of the changed lines. Review excerpts for sensitive information before sending.

Choose edits from at least two posts. With three or more eligible posts the latest one stays out for a manual check. Preview shows the analysis request. Analyze sends the selected excerpts (8,000 characters maximum) and fixed instructions to the selected CLI, using its saved model. Compare suggestions with your held-back edit. Only rules you choose and save persist in Writing Settings → Your voice → Rules, where you can edit, enable or export Markdown. This is prompt guidance. There is no model training or automated quality score.

## Assisted editing

Select a word, sentence or paragraph in the editor and press ⌘K. Describe the change in chat, then choose Approve to replace that exact occurrence or Decline to leave the draft alone. Fold also shows the latest pending rewrite directly below the passage. Red strikethrough marks removals and green marks additions. Choose Accept, Reject or Refine there, even with chat closed. Refine keeps the original selection in place and includes the previous instruction and proposed text in the next request, even with chat history off. Type a follow-up or choose Rewrite from scratch in my voice to send a new request with your enabled context. In the editor, ⌘Z undoes the accepted change and ⇧⌘Z redoes it. Compare shows both versions. Select multiple paragraphs in one continuous selection to rewrite them together. Additional selections supply context. If fewer paragraphs come back, review the shorter edit separately or reuse the prompt to try again. Switch to Ask for a conversation without proposing edits.

With no selection, ⌘K opens a searchable command palette. Navigate with arrows, Return and Escape. Use the chat bubble to toggle the panel directly. Select text in Write, Split, Source or the preview and press ⌘K to attach it to chat instead. Click a preview image first to attach its alt text and path. For Codex, Claude and Antigravity, Fold also attaches up to four quoted images from the connected Git snapshot. Uncheck a thumbnail to send just the Markdown for that image. Fold reads PNG, JPEG, WebP and GIF (first frame), resizes large images and skips unsupported files, missing paths, and external hosts. Antigravity reads temporary PNG copies with its file viewer. Fold removes the temporary folder after the request. Use Expand on a shortened message to read or copy the full selection, then Collapse to shorten it again. Only unique, exact matches in the article body can be rewritten from the preview. Front matter stays local. Repeat for more passages and send when ready. Ask sends the article title, request, quotes, any context chosen via + and up to eight previous completed exchanges from this provider on this post. Opening prompts attach the first paragraph. Other whole-post prompts attach the full article when there are no quotes. Rewrite targets the first quote, or the full body if no quote is attached. Review before applying. A changed body blocks stale proposals. Chat threads live in memory until cleared or the app quits. Closing the panel leaves replies running. Stop terminates the local client.

To change a graph, select its Markdown image and press ⌘K. Requests like “Change the headline of this graph” select Edit image locally. You can override this in the composer menu. Check one image and use Codex to generate a preview. Only the selected image and instructions go to Codex in this mode. Review every label and number before applying. Fold requests the original pixel dimensions and checks the returned shape. Matching images are resized to the source dimensions. A different aspect ratio blocks the edit. Fold stores a new JPEG and updates the selected link. The limits are 24 megapixels, 16,384 pixels per side and less than 12 MB for the finished JPEG. Run FOLD_LIVE_IMAGE=1 ./test.sh to test a synthetic graph with your signed-in Codex account. This uses image generation. The original file stays intact. This supports inline Markdown images in nicklafferty.com and Growth Circuit blog posts.

The toolbar keeps the current post title visible. Hover to see the full title or pause over a button for its action and available shortcut. ⌘[ opens Write and ⌘] opens Split.

Settings → Models checks for the provider’s CLI and sign-in. You can start installation from Fold and finish sign-in in the browser. Fold loads the signed-in model lists once at launch and shares them across posts. If you change accounts or models outside Fold, click Refresh in Settings → Models.

Press ⌘E in the editor to compare the selected text or the current paragraph. Press ⌘K with no selection and choose Model scorecard to see your picks. With chat open, highlight a passage and choose Compare models from the arrow beside Send. You can also quote it with ⌘K. Edit the suggested instruction or use your own. The Evals on indicator shows Blind or Named for this post. Click × to return to a single model. Fold starts with one model per signed-in provider. Add or remove models before sending. Each gets a separate request with the same enabled context and checked images, without chat history. Each request counts toward usage. Blind comparison hides model names until you pick or skip. Turn it off for a named comparison. Read one rewrite in the full article and switch between versions with the arrows. Choose Original to check the source or All versions to compare side by side. Named comparisons show the models in both views. Pick and apply one rewrite or skip. After you apply a winner, Fold returns to single-model chat automatically. The Model scorecard under the Send arrow shows local wins and appearances separately for blind and named rounds. Only rounds with a pick count, and only models with usable rewrites participate. Automatic entries reflect the provider’s choice, which can change over time.

Choose a provider, model and effort in the composer. ⌘Return sends. Codex and Antigravity load live catalogs. Claude uses its CLI aliases and effort flags. Some combinations may depend on account access. Provider preferences persist across posts.

Topics opens Skyline. Each building represents a Markdown post on the cached default branch. Taller teal buildings have more incoming links. Orange plots have none detected. Hover to inspect, then click a building or select a title from its topic menu to open Link Paths. Select a suggested source to edit it, or use Open post for the target. Escape returns to Skyline. The previous and next buttons stay within the same link status. The inspector ranks candidates by title overlap, shared topic and outgoing links from the target. It excludes posts already linking to the target. Standard Markdown and HTML paths, relative paths and known hosts on the two original sites are supported. Unloaded content, navigation, custom routes, templates and redirects can change the real counts.

Uses existing codex, claude and agy sign-ins in ~/.local/bin, /opt/homebrew/bin or /usr/local/bin. Each invocation runs in a private temporary directory. Codex uses read-only mode, Claude disables built-in tools and external MCP configuration, Antigravity uses a sandboxed session to read a temporary input file. Provider retention, account limits, local configuration and billing apply. Use only content you want the provider to process.

## Publishing

The number on Push counts posts with unpushed edits on the active site. Press ⌘P to open the pull request editor for the current repository. Review the selected drafts, expand a post to inspect its changes, and edit the title and Markdown description. With GitHub CLI signed in, press ⌘Return to create the pull request. Fold includes approved images, checks every selected file against the latest default branch, and creates one review branch for the batch. A stale file blocks the whole push. The working tree and staging area stay untouched.

Sign in with GitHub CLI using `gh auth login` to create the PR inside Fold. If the CLI is unavailable, Fold offers to open a prefilled GitHub form. If PR creation fails after the push, retry on the existing branch. Merge on GitHub. Fold checks pending reviews when you return and every minute while active. Edits made after the push stay local. Use ⌘R for a manual refresh.

Press ⌘K and choose Change theme to switch between Paper, Studio and Midnight. In Settings → Appearance, choose a separate Dock icon. It applies while Fold is running and comes back each time you launch it. Click any colored count to jump to the next match. Run `./previews.sh` to regenerate the native style samples in Previews.

## Writing settings

Open Writing Settings from Fold’s app menu with ⌘, or the gear in Chat. Highlights controls editor colors and checks. Your voice covers the audience, style and editing rules for this site. AI chat controls instructions, files and what gets sent. Optional tools connects Decider and Jev. Preview uses the current article, provider, message and unsaved settings. It does not call a model. Preview is a snapshot. Saving a pending revision can regenerate Voice.md before a subsequent send.

Fold classifies the request locally as Question, Proofread, Polish, Voice, Review, Search or Social. No model call is needed for classification. The composer shows the inferred task. Click it to choose a different task for this message. Click the character count for the reasons and preview. Suggestions only prepare a message. Use the send control when ready.

Set an audience and site instructions for the current repository under Your voice → Audience. AI chat → Files & skills assigns guides to this site. Auto selects up to 4,200 characters of relevant excerpts from recognized writing guides. Off excludes a guide. Always and individual task selections include complete files outside the automatic allowance. New custom guides default to Always for the current site. Previously enabled custom guides retain their existing global scope unless overridden. Turning automatic selection off restores full Auto files and the configured exchange limit. Skills contribute text only. Add only trusted material you want to share. Missing explicitly assigned files block sending. Missing automatic excerpts are skipped.

**Nearby** is the default for inline edits and Evals. Change it for this chat under **+**. Fold adds a nearby Markdown heading (up to 120 characters) and one paragraph or paragraph fragment on either side of the first selection (up to 500 characters per side). This also applies to Evals. Use **Selection** for isolated fixes and **Full post** to check the opening against the conclusion or catch repetition across sections. These options control article text. Voice, history, references and metadata have separate controls. Set the default in **Settings → AI chat → What to send**.

The title defaults on, front matter and full body off. History defaults to eight exchanges per provider and article, capped at about 3,000 characters in automatic mode. Up to two short examples from Voice.md are eligible for voice and polish work. They must come from other posts on the active site. The + controls override body and example settings. Quoted passages, explicitly added references, full articles and shared notes are outside the excerpt allowance. Saved settings are local to this Mac user.

Codex gets baseInstructions, Claude gets a temporary system prompt file, and Antigravity gets a single input file with separate instructions and user sections. Provider or CLI context outside Fold is not visible in preview. Large selections may exceed provider context limits.

## Voice studio

Open the waveform button or press ⇧⌘V. The first two goals are optional. Aim for 1,000 words of samples. Save human cuts or rewrites in at least two posts to analyze recurring preferences. The edit counter uses up to 40 recent eligible revision groups. The final milestone requires saved guidance and three distinct posts containing at least 100 extractable words each. Fold checks source paths from the two profiles and approved edit analyses, and removes duplicate opening excerpts. Check authorship and overlap with manually written rules yourself.

Each run uses your selected CLI and saved model settings. Review inputs before starting. Testing uses both profile text and approved rules regardless of chat toggles. It does not include writing files, chat history or the standard editing prompt. Each of three reference passages supplies 100 to 180 words. Fold asks for a neutral outline, two independent drafts, and two anonymous judgments with opposite presentation orders. That makes 15 requests. Both judges must agree to award a win. Split votes and ties are undecided. The same model writes and judges. Three examples can reveal regressions but cannot establish statistical significance.

The first version competes against a blank style prompt. Later runs use the most recent tested version with different text. The previous three posts are preselected if still eligible. Each run generates fresh outlines and drafts. Compare similar samples and the same model over time. The chart shows individual match results against changing opponents, not an absolute quality score. Completed runs save profiles, excerpts, outlines, drafts and votes in local JSON files under ~/Library/Application Support/Folio/Trials. Stopping prevents a partial score. Already sent requests can still be billed.

Run `./test.sh` for the local regression checks. `Tests/Flows.swift` exercises the command menu, AppKit selections, image context, isolated drafts, mocked AI turns and preview scheduling. Each assertion names the expected state. Run `./test-websites.sh` for the native split-view integration tests with both trusted local repositories, or `FOLIO_TEST_WEBSITES=1 ./test.sh` for both suites. The integration tests check pane positioning, CSS, image loading and quoting, draft refresh and scroll retention. They save WebKit captures in `/private/tmp/folio-live-*.png`. The optional ./test.sh --synthetic-trial runs five Codex requests on a fictional passage. Previews/Scores.png uses simulated data.

The folded F is drawn in Sources/FoldIcon.swift. Run bash Tools/icon.sh to regenerate the icon set and in-app mark before building if the design changes.

## Post images

Open the ellipsis menu → Post images, or use ⌘K with no selection and search for “hero”, “cover”, “social” or “og:image”. Select a site style, load up to 4,000 characters of design notes or edit the brief. Save style keeps it on this Mac for that repository. Choose up to three reference images. Only selected thumbnails go to Codex. Prompt shows the brief, title and first 1,400 characters of the draft body before you generate. Generation uses your signed-in Codex CLI and requires image generation access. Import works locally.

Review the center crop (1600 × 900 hero or 1200 × 630 social JPEG), add alt text, then apply to the draft or export. Applying supports Growth Circuit YAML and nicklafferty.com TOML blog posts. Other templates support export. Growth Circuit uses heroImage and socialImage with matching alt fields. Its template controls where the hero appears. On nicklafferty.com, Hugo uses the cover for both placements. A social-only image uses the images list if there is no cover. Hugo does not store alt text for this list.

Fold keeps applied JPEGs under its local Artwork folder for revision recovery. Push includes referenced draft images and the post in one review branch. Your working checkout stays untouched.

## Optional local review

Choose a check and click **Enable & review** once per site. Fold opens [Decider for Mac](https://docs.perplexity.ai/docs/decisions/decider-for-mac) if needed, tests the connection and runs the check. If you need to install Decider, Fold offers the download. This separate menu bar app requires Apple silicon, 16 GB of memory and about 6 GB free for its 5.8 GB download. Turn it off or change the port in Writing Settings (⌘,) → Optional tools → Local review. No API key or Apple Intelligence required.

With a post open and nothing selected, press **⌘K** and type **decider**.

| Command | What to look for |
| --- | --- |
| What would I cut? | Sentences you could lose, informed by this site's voice and past edits |
| Find my opening | A stronger lead among the first five paragraphs |
| Where do I sound different? | Changes in tone, wording or rhythm |
| Check my receipts | Claims that may need evidence nearby. Verify each source yourself. |
| Did I change the meaning? | Changed numbers, links and meaning in a proposed rewrite or the local draft compared with its base |
| What can I skip? | Paragraphs that repeat an earlier point |
| Does the headline pay off? | Supporting passages for up to three parts of the headline |
| Check the share card | Crop, dimensions, legibility and relevance at feed size |

Review up to three suggestions at a time. Click a marked passage to reopen it. Cut removes the quoted text in one click. Undo restores it. Use the passage menu to preview a cut, show it in the draft or quote it in chat. Moves always include a preview. Keep dismisses the passage for this check on this draft. Quote in chat attaches the text and waits for Send. You can also check a rewrite or a proposed image before applying it, or select Decider for Mac in Link Paths to compare existing anchors.

**Review options (•••) → Review history → Test on past edits** compares Decider with word overlap on one changed and one unchanged sentence from each of up to six posts on this site. Examples exclude those posts. A changed sentence can include a rewrite. This small sample helps spot false alarms.

In **Voice studio → Results**, choose **Vote blind**. With Decider enabled, Fold predicts your pick in both orders before showing the choices. Votes are saved as you go. After the last vote, you'll see agreement and order flips. Ties and unstable predictions are excluded from agreement. You can also vote without Decider. The original comparison still uses the configured writing provider to generate and judge variants.

Local checks use the Decisions endpoint at `127.0.0.1` on port 8080 by default. Only use a trusted local server. Fold rejects redirects and has no cloud fallback for these checks. The connection test uses a sample question. Starting setup from a review continues that review after the test succeeds. The app stores review counts, dismissed text and pending cuts locally under `LocalReview` alongside its draft data. To exercise the live integration with fixtures, start Decider on port 8080 and run `FOLD_TEST_DECIDER=1 ./test.sh`.

## Link placement

In Topics, select a building and click Suggest beside a source. Review the destination path before requesting a suggestion. The two original blogs use their own route conventions. Other sites can supply a root-relative path. Preview request shows the exact article data for the selected engine.

The default uses the chat provider and its saved model. Fold sends the titles, destination description and path, plus up to ten ranked lines of plain prose. Jev is optional. Open Writing Settings (⌘,) → Optional tools → Internal links. Paste a TypeSafe API key, choose Test Connection, then Save settings to store it in macOS Keychain. A blank field keeps the saved key. Testing sends one fictional garden example to jev-latest and can count toward usage. Fold selects existing phrases locally and asks jev-latest to grade up to three candidates using the six study fields. The highest score above 0.5 is offered for review. The optional local server uses an existing OpenAI-compatible chat completions endpoint on 127.0.0.1 port 8080. It requires a separate running server. No model weights ship with the app. There is no automatic provider fallback.

Review the highlighted words, source line and exact Markdown. Apply link wraps an existing phrase in a single local draft revision and refreshes the map. Check the source in Changes before publishing. An outdated suggestion requires a fresh request. Use revision history to restore the previous draft. The selector intentionally skips lines containing Markdown links, inline code, HTML or complex markup, and may find no suitable anchor.

## Visual regression tests

Run `./visual-tests.sh` on this development Mac. It compiles a separate native harness, captures 167 states and compares them to `Tests/Visual/Baselines`. The script exits nonzero on a missing, added, resized or changed state. Open `VisualReport/index.html` to filter by flow or inspect differences. The report embeds its screenshots. Magenta pixels show changes when a state fails. Changes of 12 or less per channel and at most 20 changed pixels per image are tolerated to accommodate drawing noise.

Add `--video` to export the silent walkthrough and fast reel. Use `--record` only after inspecting intentional changes, then rerun without that flag to verify independently. The test runner installs Pillow and NumPy into a project-local virtual environment. FFmpeg is required for the videos. The harness also requires a macOS desktop session, Xcode and the two trusted local website checkouts with their build tools. It builds local templates on synthetic posts. A change in the default branch templates, installed fonts or macOS rendering can legitimately require review.

These are sampled screen states and specific interaction tests. Some are initialized directly, including mocked AI replies, Jev results, failure paths, review branch states and score history. The visual suite never submits a provider request or pushes. It complements the editor and website interaction suites. Run `FOLIO_TEST_WEBSITES=1 ./test.sh` to exercise those flows. System-owned dialogs such as file pickers and GitHub authorization are outside the visual baseline.

## Review & Polish

Fold tries Decider first on sites where you enabled it. Fold slows requests during memory warnings. If memory gets too tight or Decider is unavailable, Fold finishes automatic review with local rules and shows why. In Connection options, you can have Fold quit Decider after five idle minutes, or 60 seconds under memory pressure. This only applies when Fold launched Decider. Open **What gets checked?** to see your approval rate by reviewer and reset feedback for this site.

[See exactly what Fold checks](review-and-polish.md) before applying wording changes and internal links. Push remains a separate GitHub action.

### Live selection checks

Run `FOLD_LIVE_EDITS=1 ./test.sh --isolated` to send eight synthetic selections through your signed-in Codex CLI. Set `FOLD_LIVE_PROVIDER=agy` for Antigravity or `FOLD_LIVE_PROVIDER=claude` for Claude. This uses your subscription. The tests check exact replacements from one word to eight paragraphs and ask for two freeform rewrites. They check the accepted draft, surrounding text and numbers in each paragraph. Regular tests run without these model calls.
