# Typing in Fold

Resuming typing after a save in a 12,000-word article went from **14.34 to 7.85 ms** at the median. Across all repeated keys the median fell from **4.53 to 3.33 ms**, and p95 from **15.11 to 8.39 ms**. The typical draft also improved on the first key after saving, from 12.04 to 8.92 ms. Its overall median difference was smaller than the variation between unchanged runs.

## What I measured

Run `Tools/everyday.sh` from the checkout on a Mac with macOS 26, a logged-in desktop, Swift and Python 3. It compiles both versions, runs them in separate processes and prints the directory containing the raw samples. Pass a Git revision to override the baseline, `b5f5070`. The runner mounts Fold’s actual Desk and TextKit editor behind other windows. It uses generated posts and a disposable draft store. It skips the production app delegate, repository loading, account discovery and website builds.

I used an Apple M4 with 24 GiB RAM, macOS 26.7.3 (25G342), Swift 6.4.4, arm64, `-O -whole-module-optimization -num-threads 6`, and a 1280 × 820 window. The typical library had 150 posts and a 1,200-word article. The large library had 2,000 posts and a 12,000-word article. The first 51 articles in each library contain repeated headings, accents, Markdown links, emphasis and prose. The rest contain six sections each.

| Action | Start | Ready |
|---|---|---|
| Switch | Call the sidebar’s open action | The same editable view contains the requested body after layout and display |
| Type | Insert a character at the caret through NSTextView | TextKit, the draft binding, layout and display have returned and Core Animation has flushed |
| Save | Call the explicit save action | The revision and draft writes have returned and the window has refreshed |

These are application timings. They exclude hardware input latency and physical screen scanout. The switch timing includes a full-body equality check. For typing and saving, correctness checks follow the timer. Every key must leave the expected text, metadata and UTF-16 caret position. Every save must read back correctly. Each process must finish with exactly 50 revisions and analysis matching the final body. Highlight analysis and voice profile generation run in the background. The runner drains the voice queue before exiting.

Each process switches 50 times, then types 250 characters in one link label, saving every five characters. This deliberately exercises the first key after a save more often than uninterrupted writing does. There is a 35 ms pause between opens and a 25 ms pause between keys, outside the timers. The first mount starts after fixture construction. It measures opening the first document and mounting the editor in a fresh process, excluding process launch and disk-cache cold starts.

## Why typing

The two initial unchanged large runs gave 27.38 and 27.25 ms to switch, 15.74 and 16.08 ms to save, and 4.31 and 4.54 ms to type. I found no usage counts for these actions. With an assumed 3,000 keys, 50 article switches and 50 explicit saves in a writing day, even 1 ms less work per key adds up to 3 seconds of processing. All 50 switches together take about 1.4 seconds at the measured median. Much of the typing time can overlap the writer’s thinking and movement. These are estimates of processing time, not measured hours of productivity.

## Where the wait went

On large run 1, key index 215 took 18.96 ms. Text insertion through the model took 2.82 ms, followed by 16.14 ms of layout, display and Core Animation. The same step in the changed build took 7.87 ms (1.11 + 6.76). See the distributions below for the typical effect.

A separate seven-second main-thread sample at 1 ms intervals showed NSTextView → textDidChange → SwiftUI Binding → Desk.content → Swift’s foreign string append → NSBigMutableString character lookups. Joining front matter to the body traversed the bridged string one character at a time. In a reversible 100-iteration TextKit experiment with a roughly 71 KB body, substituting the same already-native body dropped the median join from 1.10 ms to 0.002 ms. A fresh bulk UTF-8 conversion plus join took 0.19 ms. The final path reads live editor contents. It preserves already-contiguous strings and takes a bulk snapshot for bridged text, including byte comparisons on refresh.

The snapshot alone brought the large median to 3.24 ms. The first key after a save still cost 13.23 ms. Changing the status to Editing invalidated the entire desk. Fold now observes that label separately and reuses its existing typing path when an unsent draft stays dirty. Changes in dirty state, chat activity and pending comparisons still refresh the surrounding UI. There is no additional persistent cache or new delayed write.

The follow-up sample no longer showed the foreign append. Remaining work included AppKit layout, backing layer display and reading the previous post through the binding. More aggressive incremental editing would need to handle composition, paste, undo and programmatic replacements. I stopped here to keep a single source of text and avoid a second edit history.

## Results

Each timing pair is median / nearest-rank p95 in milliseconds. Resume is the first key after each explicit save, a subset of Type. Mount and First key are single measurements per process and medians in the pooled rows. Peak is the largest physical footprint sampled at the end of a timed action. These are separate processes and include native framework allocations.

| Fixture and build | Mount | First key | Type | Resume | Switch | Save | Peak MiB |
|---|---:|---:|---:|---:|---:|---:|---:|
| typical old pooled | 180.3 | 31.2 | 3.34 / 12.67 | 12.04 / 16.78 | 16.99 / 35.76 | 14.93 / 20.10 | 161.5 |
| typical new pooled | 175.6 | 36.2 | 3.20 / 9.43 | 8.92 / 14.58 | 17.38 / 25.43 | 15.59 / 19.00 | 163.7 |
| large old pooled | 200.1 | 34.9 | 4.53 / 15.11 | 14.34 / 17.36 | 26.75 / 41.98 | 16.19 / 19.58 | 176.7 |
| large new pooled | 197.7 | 37.8 | 3.33 / 8.39 | 7.85 / 10.56 | 27.10 / 32.11 | 16.21 / 18.88 | 176.3 |

Each build and size has 996 repeated keys, 196 resumes, 196 switches and 196 saves across four fresh processes. Each action’s first measurement is excluded from repeated statistics. Old 1 and 2 ran before any implementation changes. Simple 1 used only the UTF-8 snapshot. New 1 and 2 used the final patch. I then alternated new 3, old 3, new 4, old 4. Each pair ran typical then large. Profiling and the simple prototype are excluded from pooled numbers.

| Fixture and build | Mount | First key | Type | Resume | Switch | Save | Peak MiB |
|---|---:|---:|---:|---:|---:|---:|---:|
| typical old1 | 165.6 | 36.5 | 3.41 / 12.47 | 12.00 / 14.31 | 16.11 / 17.03 | 15.07 / 20.81 | 161.2 |
| typical old2 | 177.4 | 25.9 | 3.10 / 15.55 | 12.64 / 26.15 | 16.44 / 18.69 | 13.07 / 18.88 | 145.8 |
| typical simple1 | 184.3 | 29.8 | 2.82 / 12.71 | 11.79 / 14.26 | 17.88 / 24.09 | 12.03 / 14.91 | 146.1 |
| typical new1 | 177.3 | 36.8 | 3.01 / 9.82 | 9.47 / 21.54 | 19.25 / 33.59 | 14.54 / 19.72 | 163.7 |
| typical new2 | 191.7 | 35.6 | 3.35 / 9.22 | 8.85 / 9.63 | 17.94 / 26.62 | 16.51 / 18.54 | 145.8 |
| typical new3 | 169.8 | 37.0 | 3.08 / 9.34 | 8.98 / 15.61 | 17.10 / 20.48 | 13.60 / 18.40 | 146.1 |
| typical old3 | 184.0 | 25.3 | 3.22 / 12.27 | 11.86 / 13.96 | 20.50 / 54.70 | 13.89 / 20.10 | 146.0 |
| typical new4 | 173.9 | 34.4 | 3.33 / 9.24 | 8.76 / 9.93 | 16.74 / 17.89 | 16.09 / 19.00 | 161.5 |
| typical old4 | 183.3 | 37.8 | 3.53 / 12.45 | 12.02 / 16.64 | 17.86 / 34.36 | 15.59 / 17.79 | 161.5 |
| large old1 | 209.8 | 37.3 | 4.31 / 15.50 | 14.60 / 18.32 | 27.38 / 52.29 | 15.74 / 21.45 | 176.1 |
| large old2 | 305.4 | 47.2 | 4.54 / 14.82 | 14.25 / 18.46 | 27.25 / 36.03 | 16.08 / 21.73 | 176.7 |
| large simple1 | 192.7 | 36.5 | 3.24 / 13.95 | 13.23 / 16.73 | 28.27 / 41.79 | 15.69 / 18.28 | 175.9 |
| large new1 | 232.8 | 43.8 | 3.35 / 8.31 | 7.80 / 10.56 | 28.55 / 38.99 | 15.83 / 20.22 | 175.8 |
| large new2 | 217.3 | 40.3 | 3.32 / 8.62 | 8.06 / 12.19 | 26.69 / 30.13 | 16.41 / 21.90 | 176.3 |
| large new3 | 178.0 | 35.3 | 3.28 / 8.10 | 7.72 / 9.99 | 26.89 / 41.38 | 15.92 / 18.07 | 175.8 |
| large old3 | 190.5 | 32.5 | 4.54 / 15.07 | 14.48 / 16.54 | 26.22 / 29.22 | 16.49 / 20.91 | 175.8 |
| large new4 | 176.6 | 32.0 | 3.36 / 8.51 | 7.82 / 9.83 | 26.48 / 30.75 | 16.31 / 17.98 | 176.0 |
| large old4 | 184.0 | 24.0 | 4.63 / 14.93 | 14.26 / 16.10 | 27.27 / 37.67 | 16.33 / 17.94 | 175.8 |

The long-document median and p95 improvements held in every comparison. The first key in a fresh process was slower at the median in both sizes. With four observations and overlapping ranges I can’t attribute that difference to the patch. Switch and save medians rose by 0.02 to 0.66 ms across sizes, within the original spread. The main memory tradeoff is a temporary native string for noncontiguous text. The large run’s maximum sampled footprint was essentially flat. No client requests, server work or transferred bytes are involved in this local path. The test does not measure network startup, AI jobs, sustained IME composition or the visual latency of a physical monitor.

The benchmark prints first-use measurements separately, then total, handler and display statistics. Logs include one line per action with fixture, action, index, total ms, handler ms, display ms and footprint bytes. Use the same hardware and leave the machine idle for comparisons.

## Regression checks

The existing test.sh suite passed in a disposable copy. I pointed the copy’s home directory in Core.swift at two temporary Git repositories with 16 generated posts each and limited Swift compilation to six jobs. The new test exercises decomposed accents, CJK, emoji, the UTF-16 insertion point, an immediate save, footer observation, dirty counts and restoring the original body.

The visual suite matched 166 of 167 baselines on two runs. The onboarding command palette (setup-search-posts) differed by 4,979 and 4,883 pixels. I compiled the original source and stopped its capture after the same ninth screen. Repeated unchanged captures produced both a perfect match and the same 4,979-pixel difference. The same Model scorecard row was selected. I left the baselines unchanged.
