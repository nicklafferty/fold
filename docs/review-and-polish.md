# Review & Polish in Fold

Open a post and choose **Review & Polish** or find it with ⌘K. Fold saves your current draft and runs the selected checks. Turn off any check for this site. Review the suggestions and deselect any changes you disagree with. **Apply to drafts** saves the selected edits locally. **Push** is a separate command. Review the selected files there before creating a pull request.

## Choose a reviewer

The menu at the bottom of Review & Polish offers local rules, Decider on this Mac and Jev via TypeSafe. Fold starts with Decider if you have enabled it for this site. Otherwise it uses local rules. If automatic review loses Decider or memory becomes too tight, Fold reruns the whole review with local rules and labels the results accordingly. Choosing a reviewer manually shows errors instead.

Fold sends one Decider request at a time. After each request it waits 750 ms on Macs with 16 to under 24 GB of RAM, 350 ms with 24 to under 32 GB, and 100 ms with 32 GB or more. Below 16 GB it skips Decider. During a memory warning Fold clears cached decisions and waits 3, 2 or 1 seconds respectively before the next request. Fold estimates headroom using free pages plus the smaller of the inactive and file-backed page counts. This is a heuristic. Below 1 GiB during a warning, or at critical pressure, Fold stops requesting decisions and cancels its pending HTTP request. Decider controls its own inference and may continue processing. Fold checks again on the next review.

In Settings → Optional tools → Decider → Connection options, you can ask Fold to quit Decider after five minutes without a Fold request, or after 60 seconds when macOS reports memory pressure. Both timers count from the last completed request. If pressure rises after the first minute, Fold quits Decider on its next check. If pressure clears before the minute is up, Fold waits the full five minutes. This is off by default. It only applies to the standard local app Fold launched on port 8080 while Fold is running. Fold cannot see other clients’ requests, so leave this off if you share Decider with other apps. Review & Polish can reopen it for the next decision.

Jev is optional. Add your TypeSafe key in Settings → Optional tools → Internal links. Selecting Jev prompts you before sending anything. Jev gets individual original and proposed lines for wording, or the source title and line, proposed anchor and destination path, title and short description for links. Each decision can count toward usage. Manual flags, feedback history and the rest of the article stay local. Changing checkboxes while using Jev switches back to local rules. There is no automatic cloud fallback.

While Decider is running, the editor footer shows its memory footprint and a countdown when Fold has scheduled a quit. The timer adjusts to memory pressure. Hover over the readout for details. If you opened Decider yourself, Fold leaves it running. Checking the status never starts Decider or resets the timer.

## How Fold learns

When you apply, Fold counts checked changes as accepted and unchecked ones as skipped. Uncheck everything and choose **Skip all** to reject every proposed edit. Canceling, closing, switching models and manual advisory notes do not teach the reviewer anything.

Open **What gets checked?** to see accepted and rejected counts and the percentage accepted by reviewer for this site. Only edits you could apply count toward that rate.

Fold keeps local counts for each phrase or lead-in, and for each combination of anchor text and destination. The counts are separate for each repository and shared by its reviewers. Frequent accepts move that pattern up the list. Three more skips than accepts hide the pattern. **What gets checked? → Reset this site’s feedback** clears the counts and restores hidden patterns. This changes how Fold ranks suggestions. It does not train a model.

## How the writing check works

An example from the test suite starts with “It's worth noting that fruit production increased by 15%.” The local rule offers “Fruit production increased by 15%.” The number survives. A model can decline the change if it judges that the emphasis matters. Reasonable editors can disagree.

1. Fold reads the current post body. It skips front matter, headings, fenced code, block quotes, lines with double quotation marks, and lines containing links or inline markup such as backticks, square brackets or HTML tags. The plain prose filter accepts 20 to 1,400 characters per line. It uses line patterns, so it can miss text in complex Markdown. Check your changes before pushing.
2. Fold looks for recurring patterns that need a human decision. The first match per line gets a note. A note never changes text.
3. Fold looks for one small edit per eligible line, starting with a removable lead-in. Otherwise it offers the first matching phrase substitution. It preserves the rest of the line.
4. If Decider is enabled for this site, Fold sends the original line and proposed line to the local service and asks whether the edit preserves meaning, tone and grammar. Only a cut decision proceeds. Manual notes stay visible either way. If automatic review fails, Fold reruns the check with local rules. There is no cloud fallback.
5. Fold shows the original and proposed wording. Before applying edits, Fold checks the drafts against the text it reviewed and rejects stale changes. It records each changed file in revision history as an assisted edit so the suggestion does not count as a personal writing sample.

### Examples of manual checks

| What Fold sees | Example | What to check |
| --- | --- | --- |
| Vague attribution | “Experts agree” | Who said it? Can you cite the source? |
| Inflated claim | “Marks a pivotal moment” | What changed, for whom and by how much? |
| Formulaic contrast | Two repeated clauses that reverse the first claim | Can the conclusion stand alone? |
| Editorial aside | “Underscoring the importance” | Does the preceding fact already show it? |
| Stock phrasing | “Cutting-edge technology” | What can someone do with it? |
| Generic opening | “Imagine a world where” | What actually happened? |

Fold also flags repeated plain-text passages of at least eight words after normalizing punctuation and case. Lines with digits are excluded from that repetition rule. Additional patterns cover generic advice, promotional claims, formulaic double clauses and setup sentences. A note asks you to review the text. Fold never deletes an entire repeated passage automatically.

### Examples of edits Fold can apply

Lead-ins include “It’s worth noting that,” “It is important to remember that,” “In conclusion,” “At the end of the day,” “As we all know,” “Needless to say,” and a few stock openings about a fast-paced or ever-evolving world. The rule requires at least 15 characters after the lead-in and capitalizes the next letter.

| Original | Suggested wording |
| --- | --- |
| in order to | to |
| due to the fact that | because |
| at this point in time | now |
| a wide range of | a variety of |
| on a weekly basis | weekly |
| all of the | all the |
| delve into | explore |
| delves into | explores |
| in the event that | if |
| has the ability to | can |

The exact English patterns are in [Preflight.swift](../Sources/Preflight.swift). These are limited editorial cues. The check cannot establish authorship, verify facts or automatically supply missing evidence. It does not load your installed skills, read other authors’ private voice profiles, or score your writing. Fold’s other voice and sentence-cut reviews remain separate.

## Link checks

Fold compares the current article with other articles on the same site. It skips older posts with local edits, known drafts, future dates and unsupported routes. It ranks candidates by shared words between the source body and destination title, then checks up to ten relevant prose lines per pair for an existing, unambiguous phrase. It skips existing links and avoids stacking edits on one line.

Fold checks the surrounding sentence for matching intent, so a job title in a bio is less likely to trigger a link to a hiring guide. Fold shortlists up to 24 posts each way. Anchors must start and end with meaningful words and share at least two distinct substantive words with the destination title. For looser matches, Fold also requires more evidence elsewhere on the same line. A date or two connecting words can no longer qualify on their own. Check that model names include their versions and broad phrases accurately describe specific destinations.

Each reviewer starts from the same ranked pool of up to six links per direction. Rules use the top results. Decider and Jev can veto candidates. Fold stops after three accepted links per direction. An accepted incoming link edits the older article. Include both articles in the PR if the destination is new.

## Why use editing rules?

The [RAID benchmark](https://aclanthology.org/2024.acl-long.674/) tested 12 detectors and found sensitivity to unfamiliar models and sampling settings. [Liang and colleagues](https://arxiv.org/abs/2304.02819) found a specific risk of false accusations for non-native English writers. A named phrase gives a writer something verifiable to act on.

[Vale](https://docs.vale.sh/) offers a useful model for small, inspectable rules. [Humanizer](https://github.com/blader/humanizer/blob/main/SKILL.md) and [Stop Slop](https://github.com/hardikpandya/stop-slop/blob/main/SKILL.md) offer examples of repeated constructions and verbal padding. Fold leaves adverbs, fragments and personal cadence alone in this pass. A [study of more than 400 writers](https://aclanthology.org/2025.findings-emnlp.532/) found that individual style was particularly difficult to imitate in informal blogs and forums.

[Perplexity’s description of Decider](https://www.perplexity.ai/en-GB/hub/blog/perplexity-decider) explains its ability to choose among supplied options. For link quality, [Google’s anchor guidance](https://developers.google.com/search/docs/crawling-indexing/links-crawlable) and [Nick’s linking study](https://nicklafferty.com/blog/ai-internal-linking-study/) both inform the question a reviewer should ask. Would the reader know where the link leads and want to go there at that moment?

A useful next evaluation would compare rules alone and rules with Decider on held-out drafts from each site. Measure accepted edits, later reversals, links retained after merge and missed opportunities separately. Inspect false positives on quotes, jokes, multilingual writing and technical terms before adding more automatic edits.
