# Fold 0.6.4 performance review

Dec 29, 2026 · ee29592 · local Mac · 247 files on nicklafferty.com and 23 on Growth Circuit

**Start with what writers wait for.** Split takes seconds to catch up. Review rereads the same words for every selected post. Building the voice profile takes longer as the archive grows, and that work runs on the UI thread.

## What I measured

| Operation | nicklafferty.com | Growth Circuit |
|---|---:|---:|
| Open a test post through first Split display | 3.56 s | 3.08 s |
| Attach prepared Split view, included above | 204 ms | 132 ms |
| Refresh after an edit, including debounce | 1.70 s | 3.39 s |
| Read posts from local Git on a worker | 55 ms | 25 ms |
| Check the Git ref only | 9.1 ms | 9.1 ms |
| Check saved drafts for changes | 2.50 ms | 0.18 ms |
| Build sidebar rows | 0.25 ms | 0.01 ms |
| Build topic index | 19.7 ms | 0.97 ms |
| Find related posts for one article | 0.70 ms | 0.03 ms |
| Analyze longest published post | 18.7 ms | 14.2 ms |
| Diff one appended line on that post | 1.52 ms | 0.69 ms |
| Build a rewrite prompt for that post | 2.73 ms | 1.39 ms |
| Outgoing link options on the first published post | 132 ms | 34 ms |
| Incoming link options on that post | 289 ms | 41 ms |

The two single-post link tests returned no suggestions. They measure search work only. Times exclude provider inference. One idle sample of the installed app showed 164 MiB RSS and 0% CPU. That excludes child processes such as WebKit and Decider. RSS includes shared pages.

## What to change first

1. **Split preview.** Website.swift reuses a checkout for the open article. It still launches a build after a 650 ms pause. Model.open replaces PreparedPreview on every article switch. Keep the accurate build as the source of truth. For simple prose edits, patch the matching paragraph in WebKit immediately, mark the preview as updating, and reconcile against the latest successful build. Fall back to the builder for structure, images, shortcodes and metadata. Discard stale builds by generation. Measure edit to first visible change separately from edit to verified page. Target under 100 ms for plain text. Never cache a live WebView per post.
2. **Batch Review.** PolishLogic.linkOptions tokenizes every older body for every new title. Build one set of words per eligible source in a review batch. Preserve cancellation and the existing tie break. Start with a batch-scoped index for two or more posts. Release it on completion, cancellation or memory pressure. If retained for repeat reviews, key by site and exact source revision, including unsaved edits. Recheck eligibility and all link anchors on apply. The separate outgoing pass also scans the same new article for up to 24 targets. Extract eligible lines and tokens once, then score against each target.
3. **Save and history.** Core.store.record writes a revision, rereads the archive, then regenerates Voice.md synchronously. Reading 28 revisions took 4.9 ms. Rendering the profile took 20.6 ms, rising to 205 ms at 280 repeated revisions. Persist the revision first. Cache each revision's substitutions and examples by immutable revision ID and rebuild derived output on a serial background worker. Coalesce rapid saves. Test that the latest output exactly matches a full replay, including the 30-example cap. Leave draft durability and conflict checks synchronous until separately tested.
4. **Typing and Evals.** Model.post reparses draft text for each access. Cache one parsed Post per selected path and draft generation. A hundred reads on the 20 KB sample took 9.53 ms versus 0.027 ms for stored data. On the longest file, 11.93 versus 5.64 ms. These are repeated property reads, not a typing speedup. Move Analysis off the main actor, apply only matching generations, and use a moving cursor through sorted skipped ranges. Editor.swift currently reapplies fonts across the full document after analysis. Limit styling to changed paragraphs with a full fallback. InlineEdit.swift measures a hosting view and mounts a second one, shows the deleted passage first and caps height at 55%. Give Evals one document scroller and defer computing word diffs until requested.
5. **Site switching and context.** Model.load, Library.indexOthers and the chat reference picker read overlapping Git content. Share an in-flight load by site and ref. Keep lightweight labels for background sites and at most one previous parsed snapshot under a byte budget. Recheck Git identity and overlay current local edits. Invalidate on refresh, merge and site removal. Avoid caching SwiftUI rows, cheap prompt assembly or auth credentials. The catalog already warms at startup.
6. **Memory and lower-priority paths.** Model.threads retains conversations per article, including turn snapshots. Measure retained bytes after opening and chatting on 50 articles before adding eviction. Keep unsent prompts, pending edits and active streams intact. Avoid caching raw chart images. Review onboarding, art generation, history diff, voice trials and GitHub calls already use worker tasks in key paths. Measure before changing concurrency. Push should always revalidate account, branch and file state. Avoid warming Decider just to display status. For settings, avoid repeated file reads in view bodies if profiling shows prompt planning affects scrolling.

## Link index experiment

| Incoming ranking only | Personal site, 10 queries | Growth Circuit, 8 queries |
|---|---:|---:|
| Current repeated tokenization | 1,432 ms | 59.7 ms |
| Build sets once and rank the batch | 145.7 ms | 8.47 ms |
| Reuse already built sets | 0.42 ms | 0.019 ms |
| Speedup including build | 9.8× | 7.0× |

The ordered top 24 source paths matched for all 18 queries, using 161 and 8 published articles. The first index added about 8.5 MiB to process footprint in one sample. The second reused allocated memory, so its incremental size is uncertain. The warm timing excludes index creation. These numbers cover candidate ranking only. Anchor checks, feedback, model calls and rendering still take time. A single article may gain nothing from a fresh index.

## Reproduce and verify

Run `bash Tools/profile.sh` on the signing Mac with the two existing local checkouts. The optimized Swift harness reads the local archive, writes generated profiles only under a private temporary directory and prints aggregated results. It compares ranking order with a precondition. Most numbers are medians of five runs, with three for batch work, link options and scaled history. Git reads use a detached worker. The longer history repeats real revisions ten times. No LLM usage.

Run `bash test-websites.sh` for the two isolated native WebKit workflows. The preview timings above are individual integration runs with synthetic drafts, including polling and window setup. Both passed selection mirroring, scroll, live updates, images and fallback. The 133 visual states passed separately. UI frame times, peak whole-process-tree memory, network latency, real GitHub submission, setup on a clean machine and provider inference were outside this benchmark. Treat the remaining proposals as hypotheses. No experimental optimizations were bundled into 0.6.4.
