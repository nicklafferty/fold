---
name: fold-release
description: Cut and verify a Fold Mac release, update the website, changelog and help center, then install the published app locally. Use when asked to ship Fold or resume a Fold release. For website-only work, use the website section of RELEASING.md without tagging or installing.
---

# Release Fold

Follow [RELEASING.md](../../../RELEASING.md) from the repository root. Honor any narrower request.

1. Check main, the latest stable GitHub release, tags, working tree and pending changes. Preserve unrelated work. Resume an existing release at the first incomplete step. Never retag a published version.
2. Review the diff since the previous tag against the app. Edit the affected Markdown guides in website/public/docs/, including shortcuts, limitations and examples. Update the homepage, interactive demos, FAQ and dated changelog. Link the relevant guide slugs in the new release entry. Check the generated manual and all three themes.
3. Run the release generator and checks, integration and visual tests. Commit and push the scoped changes. Build from that exact clean commit. Use the configured signing path, wait for notarization and verify the archive before publishing. Confirm GitHub serves both assets.
4. Publish the site, verify the live download, changelog, linked guides and Markdown exports. Install the verified GitHub download using the runbook. Respect a canceled quit and keep the previous app available for rollback.
5. Report the version, release and site links, docs updated, installed running version and outstanding failures. Distinguish completed steps from blocked ones. Recheck remote state before retrying a publish.
