// Each example renders as selectable HTML. Only the sample state changes on click.
const scenes = {}
const line = (left, right = '') =>
  `<div class="sample-row"><span>${left}</span><span>${right}</span></div>`
const writing = (text) => `<div class="sample-page">${text}</div>`
const quote = (text) => `<div class="sample-quote">${text}</div>`
const set = (id, title, states) => {
  const entries = Object.entries(states)
  scenes[id] =
    `<div class="fold-ui practice"><div class="practice-head"><strong>${title}</strong><div role="group" aria-label="${title}">${entries.map(([label], i) => `<button type="button" aria-pressed="${!i}">${label}</button>`).join('')}</div></div><div aria-live="polite">${entries.map(([, view], i) => `<div class="sample-body"${i ? ' hidden' : ''}>${view}</div>`).join('')}</div></div>`
}
const post = 'How marketers use AI'
const path = 'content/blog/how-marketers-use-ai.md'
const original =
  'Out of the 40 marketers I surveyed, a total of 37 said they use AI to build tools.'
const edit = 'Of the 40 marketers I surveyed, 37 use AI to build tools.'
const short = '37 of 40 marketers build tools with AI.'
const diff = writing(
  '<del>− ' + original + '</del><br><ins>+ ' + edit + '</ins>',
)
const intro = writing('<strong>' + post + '</strong><br><br>' + edit)
const title = 'Get Started'
const draft = writing(
  '<strong>' + title + '</strong><br><br>I asked 40 marketers how they use AI.',
)
const more = '<span class="update-more" aria-label="More views, update available">•••</span>'
set('install-fold', 'Update available', {
  Toolbar: line('Write　Split　' + more) + quote('Look for the dot on More views.'),
  'More views': line('Source') + line('Preview') + line('Changes') +
    line('↓ Fold 0.7.6', 'Release notes ↗') + line('Post images'),
})
export const manualUpdate = scenes['install-fold']
set('install-fold', 'One-click updates', {
  Toolbar: line('Write　Split　<span class="update-more">•••</span><button type="button" class="install-dot" aria-label="Try updating Fold"></button>') +
    quote('Try the colored dot beside More views.'),
  Restarted: line('✓ Fold 0.7.7', 'Draft saved') + intro,
})
export const oneClick = scenes['install-fold']
const updateAction = (index, label) =>
  `<button type="button" data-step="${index}">${label}</button>`
const switcher = updateAction(1, '<span class="site-mark">●</span> On My Mac　⌄')
set('install-fold', 'Update Fold', {
  Sidebar: switcher + quote('Click the site name to see the update.'),
  Download: line('✓ On My Mac', '⌘1') + line('＋ Add new website') + updateAction(2, '↓ Update Available'),
  Ready: line('Fold is ready') + quote('Fold will save your draft and restart.') +
    '<div class="restart-actions">' + updateAction(3, 'Later') + updateAction(4, 'Restart Now') + '</div>',
  Later: updateAction(2, '<span class="site-mark">●</span> On My Mac　⌄') + writing('Keep writing. Open the switcher again when you’re ready.'),
  Restarted: line('✓ Fold updated', 'Draft saved') + intro,
  '⌘K': line('Search commands', 'update') + updateAction(6, 'Check for updates ↵'),
  Available: line('A new version of Fold is available') + updateAction(2, 'Download update'),
})
export const sidebarUpdate = scenes['install-fold']
set('install-fold', 'Update Fold', {
  '⌘K': line('Search commands', 'update') + updateAction(1, 'Check for updates ↵'),
  Available: line('A new version of Fold is available') + updateAction(2, 'Download update'),
  Download: line('Downloading Fold…', '64%') +
    '<progress aria-label="Sample download" max="100" value="64" style="width:100%;accent-color:var(--focus)"></progress>' +
    quote('Fold checks the download and code signature before you restart.') + updateAction(3, 'Preview restart options'),
  Ready: line('Fold is ready to install') + quote('Fold will save your draft and restart.') +
    '<div class="restart-actions">' + updateAction(4, 'Later') + updateAction(5, 'Restart Now') + '</div>',
  Later: writing('Keep writing. Open Check for updates when you’re ready.') + updateAction(3, 'Check for updates ↵'),
  Restarted: line('✓ Fold updated', 'Draft saved') + intro + updateAction(0, 'Try again'),
})
set('local-writing', 'On My Mac', {
  'Get Started': draft,
  'New post': line('New post', '⌘N') + quote(post) + writing('# ' + post),
})
set('github-url', 'Add new website', {
  'GitHub URL':
    quote('https://github.com/nicklafferty/fold') +
    line('nicklafferty/fold', 'main'),
  'Choose folders':
    line('☑ website/public/docs/', 'Markdown') + line('☐ docs/', 'Markdown'),
})
set('content-folders', 'Content folders', {
  'Blog only':
    line('☑ content/blog/', '48') +
    line('☐ content/pages/', '6') +
    line('Library', '48 files'),
  'Both folders':
    line('☑ content/blog/', '48') +
    line('☑ content/pages/', '6') +
    line('Library', '54 files'),
})
const tellExamples = {
  1: '“a myriad of”',
  2: '“in order to” ×2',
  6: '“utilize” ×3<br>“in order to” ×2<br>“a plethora of”',
}
const tellRow = (title, count) =>
  `<div class="sample-row tell-row" style="--fill:${count < 2 ? 0 : Math.min(100, count * 12.5)}%"><span>${title}</span>${count ? `<div class="tell-preview"><button type="button" aria-label="${count} AI ${count === 1 ? "tell" : "tells"} in ${title}" aria-expanded="false">${count}</button><div role="tooltip"><strong>${count} AI ${count === 1 ? 'tell' : 'tells'}</strong><br>${tellExamples[count]}</div></div>` : ''}</div>`
set('browse-library', 'Library', {
  Sidebar: line('Working Set ⌄', 'Blog') + tellRow('Our first site audit', 2) +
    tellRow('My first week writing', 0) + tellRow('Finding broken links', 6) + tellRow('Launch notes', 0),
  'AI tells': line('Show only posts with AI tells', '3 posts') + tellRow('Finding broken links', 6) +
    tellRow('Our first site audit', 2) + tellRow('Launch notes', 1),
  'Topic Folders':
    line('⌄  AI research', '2') +
    line(post) +
    line('Comparing AI models') +
    line('›  Interviews', '8'),
  Chronological:
    line('⌄  December 2026', '2') +
    line(post, 'Dec 12') +
    line('An interview with Lucy', 'Dec 4') +
    line('›  November 2026', '8'),
})
const result = quote(post + '<br><small>' + path + '</small>')
set('find-posts', 'Find a post · ⌘K', {
  Title: line('⌕  how marketers', '↵') + result,
  'URL slug': line('⌕  how-marketers-use-ai', '↵') + result,
  'Open post': intro,
})
set('commands', 'Command palette', {
  '⌘K':
    quote('⌕  Search commands, titles or URLs…') +
    line('Ask AI about this post', '↵') +
    line('Remove AI writing') +
    line('What Fold has learned') +
    line('Review &amp; Polish') +
    line('What would I cut?') +
    line('Social posts') +
    line('Model scorecard') +
    line('Change theme') +
    line('Open Split', '⌘]'),
  Search: quote('⌕  embed') + line('Embed tweet', '↵') + line('Embed YouTube video') + line('Embed Spotify episode'),
  'Embed tweet': quote('https://x.com/davidsenra/status/2137652617824305626') +
    writing('{{&lt; tweet user="davidsenra" id=&quot;2137652617824305626&quot; &gt;}}'),
  Insert: writing('The prompt came from this interview.<br><br>{{&lt; tweet user="davidsenra" id=&quot;2137652617824305626&quot; &gt;}}') + line('Editing', '⌘Z to undo'),
})
export const embedReleasePalette = scenes.commands.replace(line('What Fold has learned'), '')
set('new-post', 'New post', {
  Title:
    quote(post) +
    line('Folder', 'content/blog/') +
    line('Slug', 'how-marketers-use-ai'),
  'Add summary':
    quote(post) +
    quote('What 40 marketers are building with AI.') +
    line('Save as', 'Draft'),
})
const meta = writing('---<br>title: ' + post + '<br>draft: true<br>---')
set('front-matter', 'Front matter', {
  YAML: meta,
  TOML: writing('+++<br>title = "' + post + '"<br>draft = true<br>+++'),
})
set('source', 'Edit Markdown source', {
  Write: intro,
  Source: meta + writing(edit),
})
set('markdown', 'Markdown', {
  Write: writing(
    '## Survey results<br><br>**37 marketers** build [AI tools](/tools/).',
  ),
  Preview: writing(
    '<strong>Survey results</strong><br><br><b>37 marketers</b> build <u>AI tools</u>.',
  ),
})
set('write', 'Editor', {
  Write: intro,
  Split:
    '<div class="sample-split">' +
    writing('## Survey results<br><br>' + edit) +
    writing('<strong>Survey results</strong><br><br>' + edit) +
    '</div>',
})
set('undo', 'Accepted rewrite', {
  Accept: writing(edit),
  'Undo ⌘Z': writing(original),
  'Redo ⇧⌘Z': writing(edit),
})
const splitReview = (left = 'GitHub', right = 'Your draft') =>
  '<div class="split-review">' +
  writing('<strong>' + left + '</strong><br><del>Out of the</del> 40 marketers I surveyed, <del>a total of</del> 37 <del>said they</del> use AI to build tools.') +
  writing('<strong>' + right + '</strong><br><ins>Of the</ins> 40 marketers I surveyed, 37 use AI to build tools.') +
  '</div>'
set('restore-revision', 'Revision history', {
  Changes: splitReview('Before', 'After'),
  'Full text': writing(edit),
  'Before edit': writing(original),
})
scenes['revision-history'] = scenes['restore-revision']
set('changes', 'Review changes', {
  Changes: line(path) + splitReview(),
  'GitHub version': writing(original),
})
set(
  'find-text',
  'Find in draft',
  Object.fromEntries(
    [0, 1, 2].map((i) => [
      'Match ' + (i + 1),
      line('⌕  tools', i + 1 + ' of 3') +
        writing(
          'I asked about tools. Who builds these tools? Who uses the tools?'.replace(
            /tools/g,
            () => (i-- === 0 ? '<mark>tools</mark>' : 'tools'),
          ),
        ),
    ]),
  ),
)
set('preview-width', 'Split preview', {
  Desktop: intro,
  Phone: '<div class="sample-phone">' + intro + '</div>',
})
set('markdown-preview', 'Preview', {
  Markdown: writing('## What I learned<br><br>- 40 responses<br>- 37 builders'),
  Rendered: writing(
    '<strong>What I learned</strong><br><br>• 40 responses<br>• 37 builders',
  ),
})
set(
  'themes',
  'Appearance',
  Object.fromEntries(
    ['Midnight', 'Paper', 'Studio'].map((t) => [
      t,
      '<div data-theme="' +
        t.toLowerCase() +
        '"><div class="fold-ui">' +
        intro +
        '</div></div>',
    ]),
  ),
)
set('shortcuts', 'Keyboard shortcuts', {
  Write: line('Open in new tab', '⌘T') + line('New post', '⌘N') + line('Find', '⌘F') + line('Open Split', '⌘]'),
  AI: line('Quote selection', '⌘K') + line('Compare rewrites', '⌘E'),
  Publish: line('Push', '⌘P') + line('Create pull request', '⌘Return'),
})
const models = ['GPT-6.3-Astra', 'Opus 5.6', 'Gemini Neon']
const providers = ['Codex', 'Claude', 'Antigravity']
const tools = models.map((m, i) => line(providers[i], m)).join('')
set('supported-models', 'AI tools', {
  Chat: tools,
  Review: line('Perplexity Decider', 'On this Mac'),
})
set(
  'choose-model',
  'Chat',
  Object.fromEntries(
    models.map((m, i) => [
      providers[i],
      line('Model', m) +
        quote('Rewrite the selected line in plain English.') +
        line('Send with', providers[i]),
    ]),
  ),
)
set(
  'model-effort',
  'Codex',
  Object.fromEntries(
    ['Automatic', 'Medium', 'High'].map((e) => [
      e,
      line('Model', models[0]) +
        line('Effort', e) +
        quote('Find the weakest claim in this draft.'),
    ]),
  ),
)
set('ask-ai', 'Chat', {
  'Quote · ⌘K': quote(original) + line('Ask a question', 'Selection'),
  Ask:
    quote('Which words can I cut?') +
    writing('You can drop “a total of” without losing the number.'),
})
set('multiple-quotes', 'Chat', {
  'First quote': quote(original),
  'Add selection':
    quote(original) +
    quote('Most of them use the tools every day.') +
    line('2 passages', '⌘K'),
})
set('passage-context', 'Send to AI', {
  Selection: quote(edit),
  Nearby:
    line('Survey results') +
    writing('I spoke to people in ten industries.') +
    quote(edit) +
    writing('Most use those tools every day.'),
  'Full post':
    line(post, 'Full post') +
    writing('Introduction<br>Survey results') +
    quote(edit) +
    writing('Examples<br>Methodology'),
})
set('request-preview', 'Preview exact request', {
  Message: quote('Shorten this sentence.'),
  Preview:
    line('Selection') +
    writing(edit) +
    line('Instructions') +
    writing('Shorten this sentence.'),
})
set('refine-rewrite', 'Suggested edit', {
  'First edit': diff,
  Refine:
    quote('Lead with the number. Keep it under ten words.') +
    writing('<ins>+ ' + short + '</ins>'),
  Accept: writing(short),
})
set('eval-chat', 'Send options', {
  Chat: quote('Make this shorter.') + line('Codex', 'Send ↑'),
  'Compare models':
    quote('Make this shorter.') + line('Evals on · Blind', 'Compare…'),
  Setup: tools + line('Blind comparison', 'Send 3 requests'),
})
set('eval-models', 'Compare models', {
  'Add model': tools + line('Send 3 requests'),
  'Remove Gemini':
    line('Codex', models[0]) +
    line('Claude', models[1]) +
    line('Send 2 requests'),
})
const versions = [
  short,
  edit,
  'I surveyed 40 marketers. All but three build tools with AI.',
]
set('eval-reader', 'Single view', {
  Original: writing(original),
  A: writing(versions[0]),
  B: writing(versions[1]),
  C: writing(versions[2]),
})
set('blind-comparison', 'Blind comparison', {
  Blind: versions.map((v, i) => line('ABC'[i], v)).join(''),
  'Pick B': versions
    .map((v, i) => line((i === 1 ? '✓ ' : '') + models[i], v))
    .join(''),
})
const scores = (counts) =>
  counts
    .map(
      (c, i) =>
        line(models[i], c + ' / 10') +
        '<div class="sample-meter"><div style="width:' +
        c * 10 +
        '%"></div></div>',
    )
    .join('')
set('model-scorecard', 'Model scorecard', {
  Blind: scores([5, 3, 2]),
  Named: scores([2, 4, 4]),
})
set('review-engine', 'Review &amp; Polish', {
  'Local rules': line('Checks', 'On this Mac') + line('Model', 'None'),
  Decider: line('Checks', 'On this Mac') + line('Model', 'Perplexity Decider'),
})
set('review-links', 'Internal links', {
  'To older posts':
    line(post, 'Line 6') +
    writing('I followed our <u>survey design</u> guide.') +
    line('↳ Survey design'),
  'From older posts':
    line('Survey design', 'Line 12') +
    writing('Read <u>how marketers use AI</u> for the results.') +
    line('↳ ' + post),
})
set('link-paths', 'Suggest links', {
  'Suggested sources':
    line('Post to link to', post) + line('Survey design', 'Suggest'),
  Suggest:
    writing('For an example, see <u>how marketers use AI</u>.') +
    line('↳ ' + post),
})
set('decider-memory', 'Quit Decider when idle', {
  Normal: line('Decider', '1.4 GB') + line('Quits in', '5:00'),
  'High pressure': line('Decider', '1.4 GB') + line('Quits in', '1:00'),
  'After timeout': line('Decider', 'Stopped'),
})
set('push-count', 'Local changes', {
  'All sites': line('First blog', '2') + line('Second blog', '1'),
  'First blog':
    line(post, 'Local') + line('Survey design', 'Local') + line('Push', '2'),
})
const conflictReview = (comparison) => set('resolve-conflict', 'Review GitHub changes', {
  Compare: comparison +
    '<button data-step="1">Keep my draft</button> <button data-step="2">Use GitHub version</button>',
  Draft: writing(edit) + line('Ready for review', 'Create pull request ⌘↩') +
    '<button data-step="0">Compare again</button>',
  GitHub: writing(original) + quote('After confirmation, the post leaves this request. Your draft text stays in revision history.') +
    '<button data-step="0">Compare again</button>',
})
conflictReview(line('GitHub') + writing('<del>' + original + '</del>') +
  line('Your draft') + writing('<ins>' + edit + '</ins>'))
export const originalConflict = scenes['resolve-conflict']
conflictReview(splitReview())
set('merge-refresh', 'After a merge', {
  'Pull request': line(post, '#42') + line('View &amp; Merge on GitHub', '↗'),
  'Refresh ⌘R': line(post, 'On main') + line('Local changes', '0'),
})
set('edit-fold-docs', 'Fold help center', {
  Folder: line('nicklafferty/fold', 'main') + line('☑ website/public/docs/'),
  Edit:
    line('supported-models.md') +
    writing('## What it is<br><br>Fold supports OpenAI models through Codex…'),
  Push:
    line('New pull request', '1 of 1 selected') +
    quote('Update the supported models guide') +
    line('☑ supported-models.md', '⌘Return'),
})
const cover = (ratio) =>
  '<div class="sample-cover" style="aspect-ratio:' +
  ratio +
  '"><strong>How marketers<br>use AI</strong></div>'
set('post-images', 'Post images', {
  Hero: cover('16/9') + line('JPEG', '1600 × 900'),
  'Social / OG': cover('1200/630') + line('JPEG', '1200 × 630'),
})
const image = quote('![Survey cover](/survey.jpg)')
set('quote-images', 'Chat', {
  Attached: image + cover('16/9') + line('✓ survey.jpg', '1 image'),
  Exclude: image + line('☐ survey.jpg', '0 images'),
})
set('preview-embeds', 'Embeds (2)', {
  'X post': line('X post', '@davidsenra') + quote('Tobi Lütke on the David Senra podcast'),
  YouTube: line('YouTube clip', 'Starts at 1:30') + quote('▶  1:30 / 4:00 · How marketers use AI'),
})
export default scenes

set('site-maintenance', 'Site maintenance', {
  'What to fix': line('How marketers use AI', '410 fewer clicks') + line('No links in', '7 posts') + line('Unresolved links', '3 posts') + '<button data-step="1">Review search traffic →</button>',
  'Lost clicks': line('Google clicks', 'Previous 90 days → Last 90 days') + line('How marketers use AI', '820 → 410') + line('Building internal links', '190 → 165') + '<button data-step="2">Ask about results →</button>',
  Chat: quote('Which post should I update first?') + writing('Start with How marketers use AI. It lost 410 clicks, half its previous traffic. Check which queries dropped before rewriting the headline.'),
})
set('maintenance-chat', 'Ask about results', {
  Ask: quote('Which page should I update?') + writing('The survey lost 410 clicks. Clarify who you surveyed in the first line.') + '<button data-step="1">Prepare edits</button>',
  Select: line('✓ How marketers use AI', '1 post') + writing('Mention the 40 marketers in the opening sentence.') + '<button data-step="2">Preview edits (1)</button>',
  Review: writing('Before · We ran a survey.') + writing('After · We surveyed 40 marketers.') + line('Apply to drafts', 'Choose the edits to keep'),
})
set('bulk-edits', 'Find & replace', {
  Find: line('Find in link URLs', '/blog/ai-survey/') + line('Replace with', '/research/ai-survey/'),
  Preview: line('How marketers use AI', '✓ Include') + line('Our survey methods', '✓ Include') + writing('Two links will point to /research/ai-survey/.'),
  Apply: writing('2 local drafts updated. Press ⌘P to review them together.'),
})
set('search-console', 'Search Console', {
  'Repo connections': line('team/blog', 'sc-domain:example.com · Active') + line('team/blog', 'https://example.com/blog/') + line('team/docs', 'No property connected') + '<button data-step="1">Add property</button>',
  Property: line('Google property', 'https://example.com/docs/') + line('Repository', 'team/docs') + '<button data-step="2">Connect property</button>',
  Connected: line('team/docs', 'https://example.com/docs/ · Active') + '<button data-step="1">Add property</button>',
  'Lost clicks': line('How marketers use AI', '820 → 410 clicks') + line('Change', '410 fewer clicks') + line('Impressions', '28,650') + line('CTR', '1.4%'),
  'Low CTR': line('Building internal links', '12 clicks from 1,200 impressions') + writing('Review the page title and description.'),
})
set('activate-fold', 'Activate Fold', {
  Trial: '<p>Try Fold free for 7 days. No card required.</p><button data-step="1">Try a sample license</button>',
  Activate: '<p>FOLD1.•••••••• · Example only</p><button data-step="2">Activate example</button>',
  Ready: '<strong>Ready to write offline</strong><p>Continue to setup. Find your order later in Settings → License &amp; billing → Open Stripe billing.</p><button data-step="0">Try again</button>',
})
set('social-posts', 'Social posts', {
  Drafts: '<div class="sample-row"><strong>◕ 4/5 · Share on social</strong><span>X · Sample draft</span></div><label>Edit the finding<textarea rows="3" data-social-copy>37 of the 40 marketers I surveyed built tools with AI. What did you build?</textarea></label><button data-step="1">Try a sample queue</button>',
  Queue: '<strong>Next available · X</strong><p data-social-result></p><button data-step="2">Simulate publishing</button>',
  Sent: '<strong>● 5/5 · Shared</strong><p data-social-result></p><button data-step="3">See sample results</button>',
  Insights: line('Sample impressions', '1,820') + line('Clicks', '22') + line('Comments', '3') + '<button data-step="0">Edit draft again</button>',
})
export const originalSocial = scenes['social-posts']
set('social-posts', 'Social posts', {
  Plan: line('◕ 3/5 · Draft social posts','Article live') + '<strong>How marketers use AI</strong>' + line('Day 1 · X','Lead with the result') + line('Day 2 · LinkedIn','Tell the story') + line('Day 4 · X thread','Teach the process') + line('Day 7 · LinkedIn','Invite replies') + '<button data-step="1">Compare three drafts</button>',
  Compare: '<strong>Pick an opening for X</strong>' + ['37 of the 40 marketers I surveyed build tools with AI.', 'I asked 40 marketers what they build with AI. Only three said nothing.', 'Who builds tools with AI? In my survey, 37 out of 40 marketers do.'].map((s,i)=>'<div class="sample-row"><span>'+s+'</span><button data-opening data-step="2">Pick '+ 'ABC'[i]+'</button></div>').join(''),
  Draft: '<label>Edit the post<textarea rows="3" data-social-copy>37 of the 40 marketers I surveyed build tools with AI.</textarea></label><button data-step="3">Try a sample graphic</button>',
  Graphic: '<div data-art-card><small>Marketing survey</small><strong>37 of 40</strong>marketers build tools with AI</div><div class="sample-row"><button data-art-style>Change style</button><span>X · 1600 × 900</span></div><button data-step="4">Preview in queue</button>',
  Queue: '<strong>Next available · X</strong><p data-social-result></p><button data-step="5">See sample results</button>',
  Insights: line('Sample impressions', '1,820') + line('Clicks', '22') + line('Comments', '3') + '<button data-step="0">Back to the plan</button>',
})
set('editor-tabs', 'Open drafts', {
  'AI survey': writing('37 of the 40 marketers I surveyed build tools with AI.') + '<button data-step="1">Open methods in a new tab</button>',
  Methods: writing('I asked 40 marketers what they built last month.') + '<button data-step="0">Back to AI survey</button>',
})
set('rewrite-post', 'Refresh post', {
  Audit: '<div class="refresh-pair"><div><strong>Update first</strong><p>“Most marketers” hides the most interesting part of your survey. Give readers the count and the sample size.</p></div><div><label>How many of the 40 marketers built tools with AI?<input data-count type="number" min="0" max="40" required value="37"></label></div></div><button data-step="1">Prepare edits</button>',
  Review: '<div class="refresh-pair"><div><strong>Original</strong><p>Most marketers I surveyed use AI to build tools.</p></div><label>Suggested<textarea data-wording rows="4" required></textarea></label></div><div class="sample-row"><button data-original data-step="2">Keep original</button><button data-step="2">Save &amp; accept</button></div>',
  Draft: '<strong>How marketers use AI</strong><div class="sample-page" data-result></div><button data-step="0">Try again</button>',
})

export const onboarding = `<div class="fold-ui lessons">
  <div role="group" aria-label="Explore the shortcut tour">
    <button aria-pressed="true">Commands</button><button aria-pressed="false">Edit a line</button><button aria-pressed="false">Evals</button>
  </div>
  <div aria-live="polite">
    <div><strong>Find any command</strong><span>Use ↑ and ↓ to explore commands. Press Return to continue the tour.</span><div><kbd>⌘</kbd><kbd>K</kbd></div></div>
    <div hidden><strong>Edit a single line</strong><span>Select a line and ask AI for a rewrite.</span><div><kbd>⌘</kbd><kbd>K</kbd></div></div>
    <div hidden><strong>Compare AI rewrites</strong><span>Compare three responses and pick your favorite.</span><div><kbd>⌘</kbd><kbd>E</kbd></div></div>
  </div>
</div>`
scenes['shortcut-tour'] = onboarding
scenes['review-polish'] = `<div class="fold-ui review rail">
<div class="bar"><strong>Review &amp; Polish</strong><span class="accent">What gets checked?</span></div>
<div class="pad">
<strong class="accent">AI tells · 1</strong><div class="field">☑　<del>It’s worth noting that 60% run agents on a schedule.</del><br>　 　60% run agents on a schedule.</div>
<strong class="accent">Links to older posts · 1</strong><div class="field">☑　We use <u>Grok Bot</u> to run Growth Circuit.</div>
<strong class="accent">Links from older posts · 1</strong><div class="field">☑　In our <u>survey of 40 marketers</u>, 37 build with AI.</div>
</div><div class="bar"><span>Local rules ⌄</span><span class="primary">Apply 3 to drafts</span></div></div>`
scenes['switch-sites'] = `<div class="fold-ui sites"><div>All sites <span>⌘0</span></div><div>nicklafferty/fold <span>⌘1</span></div><div>Field notes <span>⌘2</span></div><div class="accent">＋ Add new website</div></div>`
set('learn-cuts', 'Flag “by my reckoning” next time?', {
  Suggestion: writing('You cut or rewrote this in at least 3 editing sessions on this site. Add it to AI tells across all sites on this Mac?') +
    '<button type="button" data-step="1">Add to My phrases</button> <button type="button" data-step="2">Don’t suggest again</button>',
  Added: writing('<mark>By my reckoning</mark>, we saved six hours.') +
    line('My phrases', 'by my reckoning') + '<button type="button" data-step="0">Try again</button>',
  Dismissed: writing('By my reckoning, we saved six hours.') +
    line('Suggestion dismissed', 'No new check') + '<button type="button" data-step="0">Try again</button>',
})
// Keep the original 0.9.8 demo in the release archive.
export const originalCuts = scenes['learn-cuts']
set('learn-cuts', 'What Fold has learned', {
  Patterns: line('<strong>Frequent cuts</strong>', '') +
    line('basically', '<button type="button" data-step="1">3 sessions · 2 direct edits ↗</button>') +
    line('<strong>Emerging patterns</strong>', '') + line('as it happens', '2 sessions · 2 direct edits'),
  Posts: writing('You cut “basically” in three sessions.') +
    line('Field notes · launch.md', 'Direct edit') + line('Newsletter · april.md', 'Direct edit') +
    line('Field notes · recap.md', 'Larger cut') +
    '<button type="button" data-step="3">Dismiss</button> <button type="button" data-step="2">Add to My phrases</button>',
  Added: writing('We <mark>basically</mark> rebuilt the site in a week.') +
    line('My phrases', 'basically') + '<button type="button" data-step="0">Try again</button>',
  Dismissed: writing('Fold won’t suggest “basically” again. You can still add it in My phrases.') +
    '<button type="button" data-step="0">Try again</button>',
})
set('always-keep', 'Add to Always keep?', {
  Suggestion: writing('You kept this phrase in 3 reviews. Fold can stop flagging it across all sites on this Mac.') +
    line('“in order to”', '<button type="button" data-step="1">Always keep</button>') +
    '<button type="button" data-step="2">Not now</button>',
  Saved: writing('I checked 48 posts in order to find broken links.') +
    line('Always keep', 'in order to') + '<button type="button" data-step="0">Try again</button>',
  Skipped: writing('I checked 48 posts <mark>in order to</mark> find broken links.') +
    line('Still checking', '0 of 3 reviews') + '<button type="button" data-step="0">Try again</button>',
})
set('highlight-rules', 'Manage phrases', {
  'Common phrases': line('research shows', 'In this post') + line('utilize', 'In this post') +
    writing('<mark>Research shows</mark> readers skim.<br>Profound’s research shows readers skim.'),
  'My phrases': line('Add a phrase', 'move the needle') +
    writing('Did the change <mark>move the needle</mark>?') + line('Your call', 'Rewrite'),
  'Always keep': line('utilize', 'Check again') +
    writing('We utilize 12 tools <mark>in order to</mark> publish each issue.'),
})
set('ai-tells', 'Remove AI tells', {
  Highlights: writing('<mark>It’s worth noting that</mark> we <mark>utilize</mark> 12 tools.'),
  Review: writing('<del>It’s worth noting that we utilize 12 tools.</del><br><ins>We use 12 tools.</ins>'),
  'Apply all edits': writing('We use 12 tools.') + line('Undo', '⌘Z'),
})
