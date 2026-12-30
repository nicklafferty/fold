# What Fold flags as AI tells

Fold looks for places an editor might cut or ask a question. A match gives no evidence about the author of an individual draft.

## Evidence and limits

- [Kobak and colleagues, Science Advances](https://pubmed.ncbi.nlm.nih.gov/40601754/) measured vocabulary shifts across more than 15 million biomedical abstracts. Their unit of analysis is a corpus. A personal blog or sales page has a different baseline.
- [Juzek and Ward, COLING](https://aclanthology.org/2025.coling-main.426/) studied why some words appear unusually often in model output. Fold prefers constructions like “delve into” over isolated adjectives that might have a technical meaning.
- [GPTZero’s vocabulary comparison](https://gptzero.me/ai-vocabulary) offers candidate phrases across a commercial dataset. [TextPulse’s paired rewriting study](https://textpulse.ai/research/ai-vocabulary-fingerprint) reports a different result for “delve into”. A useful edit should stand on its own regardless of how common a phrase is in either dataset.
- [Wikipedia’s editor guide](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing) describes recurring patterns including inflated significance, vague attribution and formulaic contrasts. These are editorial observations. A contrast may be deliberate, so Fold asks the writer to review it.

## Adding a rule

In Sources/VoiceCleanup.swift, use plain for short replacements and lead for removable sentence openings. A note needs an actionable question. The scanner also uses Review & Polish notes. Keep any new alternatives noncapturing and bounded to one line. Add a positive example and a nearby counterexample to Tests/Drafts.swift. Test numbers, quotes, links, Unicode, partial application and undo before shipping.

The optional local comparison sees the original and proposed lines. Its vote can uncheck a suggestion. The writer makes the final call. Always keep records an explicit preference for the highlight scanner across this Mac’s posts. Review & Polish has its own site-specific feedback history.
