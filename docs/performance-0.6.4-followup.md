# Fold performance after 0.6.4

## Native editor

Run `bash Tools/app-profile.sh` with the local site checkout available. The reference build used the same harness with 0.6.4 sources. Both builds use Swift whole-module optimization and temporary draft stores. The test mounts a native 1280 × 820 window, opens 50 articles, inserts 60 characters through TextKit in the longest article and saves 20 times. It checks the saved history. Measurements include view layout and a display flush. The first-editor metric starts at window attachment and excludes process launch, network refresh, model discovery and preview warmup.

Median of three alternating runs per build. For switch, typing and save times the table uses the median of each run’s statistic. Footprint is a process snapshot in decimal MB.

| Measurement | 0.6.4 | Updated |
| --- | ---: | ---: |
| Window to editor (ms) | 358.7 | 261.6 |
| Switch post (ms) | 29.8 | 14.2 |
| Keystroke (ms) | 18.2 | 5.2 |
| Keystroke p95 (ms) | 22.4 | 16.8 |
| Save (ms) | 178.2 | 19.3 |
| Footprint after 50 opens (MB) | 356.5 | 179.2 |
| Footprint at end (MB) | 190.3 | 170.3 |

The editor now reuses its text view, clears undo when switching posts and avoids repeating whole-document work during typing. The sidebar skips unchanged rows. Empty chat sessions no longer accumulate as you browse. Draft and revision writes remain synchronous. Voice profile generation runs separately on a serial queue and reuses earlier contributions. The save numbers measure the time before control returns to the writer, excluding background profile work.

## Repositories and internal links

Run `bash Tools/profile.sh` against the same Git revisions. Local changes are overlaid separately. The repository cache holds at most two snapshots with a 16 MiB estimated text budget and clears on memory pressure. The ref check still runs on a hit.

| Local operation | nicklafferty.com | Growth Circuit |
| --- | ---: | ---: |
| Read posts, cold / cached | 56 / 9 ms | 27 / 9 ms |
| Rank candidates, original / indexed including build | 1,454 / 147 ms | 60 / 8.6 ms |
| Incoming suggestions, original / indexed including build | 2,732 / 1,501 ms | 327 / 277 ms |

Ranking preserved candidate order across 10 and 8 posts respectively. Both paths found six suggestions on the first site and one on the second. These timings exclude model inference. Reusing the same index saves most ranking work. Validating possible anchors still takes most of the remaining time.

## Split preview

One isolated run of `./test-websites.sh` per site. Warm attachment took 215 ms for Hugo and 130 ms for Astro. A plain-text change became visible in 29 ms and 14 ms. The full rebuild including debounce took 1.32 s and 2.96 s, previously 1.70 s and 3.39 s. Rebuild times vary with machine load. Selection, scroll sync, images and fallback preview passed. Cold website builds remain the slowest step.
