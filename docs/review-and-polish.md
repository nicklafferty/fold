# Review & Polish in Fold 0.4.0

Open a post and choose **Review & Polish** or find it with ⌘K. Fold saves your current draft and runs the selected checks. Turn off any check for this site. Review the suggestions and deselect any changes you disagree with. **Apply to drafts** saves the selected edits locally. **Push** is a separate command. Review the selected files there before creating a pull request.

## How the writing check works

An example from the test suite starts with “It's worth noting that fruit production increased by 15%.” The local rule offers “Fruit production increased by 15%.” The number survives. When we tested that same sentence with the optional local model, it chose to keep the original. Reasonable editors can disagree.

1. Fold reads the current post body. It skips front matter, headings, fenced code, block quotes, lines with double quotation marks, and lines containing links or inline markup such as backticks, square brackets or HTML tags. The plain prose filter accepts 20 to 1,400 characters per line. It uses line patterns, so it can miss text in complex Markdown. Check your changes before pushing.
2. Fold looks for six kinds of wording that need a human decision. The first match per line gets a note. A note never changes text.
3. Fold looks for one small edit per eligible line, starting with a removable lead-in. Otherwise it offers the first matching phrase substitution. It preserves the rest of the line.
4. If Decider is enabled for this site, Fold sends the original line and proposed line to the local service and asks whether the edit preserves meaning, tone and grammar. Only a cut decision proceeds. Manual notes stay visible either way. A service failure stops the check. There is no cloud fallback.
5. Fold shows the original and proposed wording. Before applying edits, Fold checks the drafts against the text it reviewed and rejects stale changes. It records each changed file in revision history as an assisted edit so the suggestion does not count as a personal writing sample.

### Six manual checks

| What Fold sees | Example | What to check |
| --- | --- | --- |
| Vague attribution | “Experts agree” | Who said it? Can you cite the source? |
| Inflated claim | “Marks a pivotal moment” | What changed, for whom and by how much? |
| Formulaic contrast | Two repeated clauses that reverse the first claim | Can the conclusion stand alone? |
| Editorial aside | “Underscoring the importance” | Does the preceding fact already show it? |
| Stock phrasing | “Cutting-edge technology” | What can someone do with it? |
| Generic opening | “Imagine a world where” | What actually happened? |

### Edits Fold can apply

Lead-ins include “It’s worth noting that,” “It is important to remember that,” “In conclusion,” “At the end of the day,” “As we all know,” “Needless to say,” and a few stock openings about a fast-paced or ever-evolving world. The rule requires at least 15 characters after the lead-in and capitalizes the next letter.

| Original | Suggested wording |
| --- | --- |
| in order to | to |
| due to the fact that | because |
| at this point in time | now |
| a wide range of | many |
| delve into | explore |
| delves into | explores |
| in the event that | if |
| has the ability to | can |

The exact English patterns are in [Preflight.swift](../Sources/Preflight.swift). These are limited editorial cues. The check cannot establish authorship, verify facts or automatically supply missing evidence. It does not load your installed skills, read other authors’ private voice profiles, or score your writing. Fold’s other voice and sentence-cut reviews remain separate.

## Link checks

Fold compares the current article with other articles on the same site. It skips older posts with local edits, known drafts, future dates and unsupported routes. It ranks candidates by shared words between the source body and destination title, then checks up to ten relevant prose lines per pair for an existing, unambiguous phrase. It skips existing links and avoids stacking edits on one line.

Without Decider, a multiword phrase must appear in the destination title. With Decider, Fold sends the title, path, description and up to three candidate phrases with their lines to the local model. It can decline all of them. Fold asks about at most eight pairs in each direction and suggests up to three links each way. An accepted incoming link edits the older article. Include both articles in the PR if the destination is new.

## Why use editing rules?

The [RAID benchmark](https://aclanthology.org/2024.acl-long.674/) tested 12 detectors and found sensitivity to unfamiliar models and sampling settings. [Liang and colleagues](https://arxiv.org/abs/2304.02819) found a specific risk of false accusations for non-native English writers. A named phrase gives a writer something verifiable to act on.

[Vale](https://docs.vale.sh/) offers a useful model for small, inspectable rules. [Humanizer](https://github.com/blader/humanizer/blob/main/SKILL.md) and [Stop Slop](https://github.com/hardikpandya/stop-slop/blob/main/SKILL.md) offer examples of repeated constructions and verbal padding. Fold leaves adverbs, fragments and personal cadence alone in this pass. A [study of more than 400 writers](https://aclanthology.org/2025.findings-emnlp.532/) found that individual style was particularly difficult to imitate in informal blogs and forums.

[Perplexity’s description of Decider](https://www.perplexity.ai/en-GB/hub/blog/perplexity-decider) explains its ability to choose among supplied options. For link quality, [Google’s anchor guidance](https://developers.google.com/search/docs/crawling-indexing/links-crawlable) and [Nick’s linking study](https://nicklafferty.com/blog/ai-internal-linking-study/) both inform the question a reviewer should ask. Would the reader know where the link leads and want to go there at that moment?

A useful next evaluation would compare rules alone and rules with Decider on held-out drafts from each site. Measure accepted edits, later reversals, links retained after merge and missed opportunities separately. Inspect false positives on quotes, jokes, multilingual writing and technical terms before adding more automatic edits.
