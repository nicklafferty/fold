// Each example plays only in the sample pane. Leave browser and clipboard keys alone.
{
  const root = document.querySelector('#shortcuts')
  const title = 'How marketers use AI'
  const line = '37 of 40 marketers build tools with AI.'
  const caret = '<i></i>'
  const panel = (label, body) => '<div class="km-sheet"><small>' + label + '</small>' + body + '</div>'
  const draft = (text = line) => `<div class="km-article"><strong>${title}</strong>${text}</div>`
  const menu = (first, second) => '<mark>' + first + '</mark><br>' + second
  const command = 'commands'
  const site = panel('All sites', 'My blog<br>Field notes')
  const push = panel('New pull request', '✓ ' + title + '<br><mark>Create pull request</mark>')
  const find = (n) =>
    panel(
      'Find “tools” · ' + n + ' of 2',
      (n === 1 ? '<mark>Tools</mark>' : 'Tools') +
        ' for work<br>37 marketers build ' +
        (n === 2 ? '<mark>tools</mark>' : 'tools') +
        '.',
    )
  const entry = (key, action, before, after, tip) => ({ key, action, before, after, tip })
  const move = (key, action, from, to, tip) => entry(key, action, draft(from), draft(to), tip)
  const list = root.querySelector('.key-list'),
    search = root.querySelector('.key-browser input')
  const sample = root.querySelector('.key-sample'),
    replay = root.querySelector('.key-replay')
  const paths = {
    library: 'M3 4h18v16H3z M9 4v16',
    search: 'M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0 M15 15l6 6',
    page: 'M5 2h9l5 5v15H5z M14 2v6h5 M9 12h6 M9 16h5',
    plus: 'M5 12h14 M12 5v14',
    chat: 'M3 4h18v13H10l-5 4v-4H3z',
    settings: 'M3 7h4m4 0h10M3 17h10m4 0h4 M7 4h4v6H7z M13 14h4v6h-4z',
    split: 'M3 4h18v16H3z M12 4v16',
    clock: 'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M12 7v5l3 2',
    star: 'M12 2l3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1z',
    close: 'M6 6l12 12 M6 18L18 6',
    replay: 'M4 10a8 8 0 1 1 1 7 M4 4v6h6',
  }
  const icon = (name) =>
    `<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[name]}"/></svg>`
  const posts = [
    ['AI survey', title, line, 'I asked what they built first.'],
    [
      'Survey methods',
      'Who I asked',
      'I spoke with 40 marketers about the tools they built.',
      'I asked for a working example.',
    ],
    [
      'Field notes',
      'Inside the interviews',
      'One marketer showed me a tool that sorts new leads.',
      'We tried it together.',
    ],
    [
      'Research notes',
      'The first prototype',
      'I started with a spreadsheet and one small task.',
      'Then I timed it.',
    ],
  ]
  const tool = (id, name, label) =>
    `<button data-mini="${id}" aria-label="${label}" title="${label}">${icon(name)}</button>`
  const options = [
    ['chat', 'Ask AI about this post', 'chat', ''],
    ['split', 'Open Split', 'split', '⌘]'],
    ['history', 'Revision history', 'clock', '⇧⌘H'],
    ['settings', 'Writing settings', 'settings', '⌘,'],
  ]
  const article = (index) => {
    const [, heading, body, last] = posts[index]
    return `<div class="km-article"><strong>${heading}</strong>${body}<div>${last}</div></div>`
  }
  const sidebar = (index) => `<div class="km-side"><strong>${icon('star')} Pinned</strong>
    ${posts.map(([name], i) => `${i === 1 ? '<strong>' + icon('library') + ' Library</strong>' : ''}<button data-mini="post${i}" aria-pressed="${index === i}">${icon('page')}${name}</button>`).join('')}</div>`
  const splitView = `<div class="km-split">
    <div><small>Write</small><strong>## The result</strong>${line}</div>
    <div><small>Preview</small><strong>The result</strong>${line}</div></div>`
  const settingsView = `<div class="km-prefs">
    <strong>Writing highlights</strong>
    ${['Long sentences', 'Adverbs', 'AI tells'].map((label, i) => `<button role="switch" aria-checked="${i !== 1}" data-mini="switch"><span>${label}</span><span></span></button>`).join('')}
    <div>We <span>quickly</span> checked the results. <span>It’s worth noting</span> that <span>37 of 40 marketers build tools with AI.</span></div></div>`
  const palette = (tab) => `<div class="km-overlay"><div class="km-palette">
    <div>${icon('search')}<input aria-label="${tab ? 'Search posts' : 'Search commands'}" placeholder="${tab ? 'Open post in new tab…' : 'Search commands…'}" autocomplete="off">${tool('write', 'close', 'Close search')}</div>
    <div class="km-results"></div></div></div>`
  const tabs = (index) =>
    `<div class="km-tabs">${[0, activeTab].map((i) => `<button data-mini="tab${i}" aria-pressed="${index === i}">${icon('page')}${posts[i][0]}</button>`).join('')}${tool('new', 'plus', 'Open another tab')}</div>`
  const views = {
    write: article(0),
    split: splitView,
    settings: settingsView,
    navigate: article(0) + palette(false),
    commands: article(0) + palette(false),
    new: article(0) + palette(true),
    history: panel('Revision history', menu('Today · 9:30 AM', 'Yesterday · 2:10 PM')),
    chat: panel('Chat', 'Ask about this post…' + caret),
    compare: `<div class="km-split"><div><small>Rewrite A</small>37 of 40 marketers build tools with AI.<button data-mini="pick0">Pick A</button></div><div><small>Rewrite B</small>I asked 40 marketers. 37 build tools with AI.<button data-mini="pick1">Pick B</button></div></div>`,
    pick0: draft(line),
    pick1: draft('I asked 40 marketers. 37 build tools with AI.'),
  }
  let activeTab = 1,
    openPost = 0
  function render(view, index = openPost, content = '') {
    openPost = index
    const open = view === 'library'
    const isTab = view === 'tab'
    const body = content || (view === 'write' ? article(index) : views[view]) || article(index)
    sample.innerHTML = `<div class="km-bar">${tool(open ? 'write' : 'library', 'library', open ? 'Hide library' : 'Show library')}
      <button data-mini="write" aria-pressed="${view === 'write'}">Write</button><button data-mini="split" aria-pressed="${view === 'split'}">Split</button>
      ${tool('new', 'plus', 'New tab')}${tool('commands', 'search', 'Commands')}${tool('settings', 'settings', 'Writing settings')}</div>
      <div class="km-body">${open ? sidebar(index) : ''}<div class="km-pane">${isTab ? tabs(activeTab) : ''}${body}</div></div>`
    if (view === 'new')
      sample
        .querySelector('.km-pane')
        .insertAdjacentHTML('afterbegin', '<div class="km-tabs"><span>AI survey</span><span>New tab</span></div>')
    const input = sample.querySelector('input')
    if (!input) return
    const items =
      view === 'new' ? posts.slice(1).map(([name], i) => ['tab' + (i + 1), name, 'page', '.md']) : options
    const results = sample.querySelector('.km-results')
    let selected = view === 'navigate' ? 1 : 0
    function searchItems() {
      const rows = items.filter(([, name]) => name.toLowerCase().includes(input.value.trim().toLowerCase()))
      selected = Math.max(0, Math.min(rows.length - 1, selected))
      results.innerHTML =
        rows
          .map(
            ([action, name, symbol, hint], i) =>
              `<button data-mini="${action}" aria-pressed="${i === selected}">${icon(symbol)}${name}<span>${hint}</span></button>`,
          )
          .join('') || '<small>No results. Try a shorter search.</small>'
    }
    input.oninput = () => {
      selected = 0
      searchItems()
    }
    input.onfocus = () => clearTimeout(timer)
    input.onkeydown = (e) => {
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        e.preventDefault()
        selected += e.key === 'ArrowDown' ? 1 : -1
        searchItems()
        results.children[selected]?.scrollIntoView({ block: 'nearest' })
      } else if (e.key === 'Enter') results.querySelector('[aria-pressed=true]')?.click()
      else if (e.key === 'Escape') render('write')
    }
    searchItems()
  }
  sample.onclick = (e) => {
    const b = e.target.closest('[data-mini]')
    if (!b) return
    clearTimeout(timer)
    const id = b.dataset.mini
    if (id === 'switch') {
      b.setAttribute('aria-checked', b.getAttribute('aria-checked') !== 'true')
      return
    }
    if (id.startsWith('post')) render('library', Number(id.slice(4)))
    else if (id.startsWith('tab')) {
      const index = Number(id.slice(3))
      if (index) activeTab = index
      render('tab', index)
    } else render(id)
    if (e.detail === 0)
      (sample.querySelector('input, [aria-pressed=true], [role=switch]') || sample.querySelector('button')).focus({
        preventScroll: true,
      })
  }
  root.addEventListener('keydown', (event) => event.stopPropagation())
  replay.innerHTML = icon('replay') + 'Replay shortcut'
  const groups = {
    Workspace: [
      entry(
        '⌘]',
        'Split preview',
        views.write,
        'split',
        'Open your draft and website preview side by side at equal widths.',
      ),
      entry('⌘[', 'Write', views.split, 'write', 'Return to a full-width editor.'),
      entry('⌘B', 'Toggle sidebar', views.write, 'library', 'Show or hide the library.'),
      entry('⌘T', 'New tab', views.write, 'new', 'Search your library and press Return to open another post.'),
      entry(
        '⌘K',
        'Commands or quote selection',
        views.write,
        'commands',
        'With text selected, quote it in chat. Otherwise search commands and posts.',
      ),
      entry(
        '⌘E',
        'Compare AI edits',
        draft('<mark>' + line + '</mark>'),
        'compare',
        'Compare rewrites of the selection or current paragraph.',
      ),
      entry('⌘P', 'Review changes in Push', draft(), push, 'Review your changes before creating a pull request.'),
      entry(
        '⌘,',
        'Settings',
        views.write,
        'settings',
        'Adjust your writing preferences and review all shortcuts.',
      ),
    ],
    Sites: [
      entry('⌘0', 'All sites', draft(), site, 'Browse posts across your sites.'),
      entry(
        '⌘1–9',
        'Switch sites',
        site,
        panel('Site 2 · Field notes', menu('Research notes', 'Interviews')),
        'Use a site’s number in the website switcher. This example uses ⌘2.',
      ),
      entry(
        '⇧⌘O',
        'Add website',
        site,
        panel('Add new website', '<mark>Select folder</mark><br>Or enter a GitHub URL'),
        'Connect a local folder or a GitHub repository.',
      ),
      entry(
        '⌘R',
        'Refresh from GitHub',
        panel('My blog', 'Last checked yesterday'),
        panel('My blog', '✓ Up to date with GitHub'),
        'Fetch the latest changes from GitHub.',
      ),
    ],
    Writing: [
      entry('⌘N', 'New post', draft(), panel('New post', 'Title ' + caret + '<br>Draft'), 'Start a new article.'),
      entry(
        '⌘S',
        'Save revision',
        draft(),
        panel('Revision saved · Just now', line),
        'Save a local revision you can revisit.',
      ),
      entry(
        '⇧⌘H',
        'Revision history',
        draft(),
        panel('Revision history', menu('Today · 9:30 AM', 'Yesterday · 2:10 PM')),
        'Compare this draft with earlier versions.',
      ),
      entry(
        '⌘Return',
        'Send chat message',
        panel('Chat', 'Shorten this paragraph.' + caret),
        panel('You · Sent', 'Shorten this paragraph.'),
        'Send the message in the focused chat.',
      ),
      move('⌘Z', 'Undo edit', line, 'I asked 40 marketers.', 'Undo your last edit or local review change.'),
      move('⇧⌘Z', 'Redo edit', 'I asked 40 marketers.', line, 'Restore the edit you just undid.'),
      entry('⌘F', 'Find in editor', draft(), find(1), 'Look for a phrase in this draft.'),
      entry('⌘G', 'Next match', find(1), find(2), 'Jump to the next match.'),
      entry('⇧⌘G', 'Previous match', find(2), find(1), 'Jump back to the previous match.'),
      entry(
        '⇧⌘F',
        'Find across site',
        draft(),
        panel('Find & replace · “tools”', menu('AI survey · 2 matches', 'Field notes · 1 match')),
        'Find text across files and preview replacements.',
      ),
    ],
    'Text editing': [
      move(
        '⌥← / ⌥→',
        'Move by word',
        caret + line,
        '37 ' + caret + 'of 40 marketers build tools with AI.',
        'Move one word left or right.',
      ),
      move(
        '⌘← / ⌘→',
        'Start or end of line',
        '37 ' + caret + 'of 40 marketers',
        '37 of 40 marketers' + caret,
        'Jump to either edge of a line.',
      ),
      move(
        '⌘↑ / ⌘↓',
        'Start or end of document',
        caret + 'The survey<br>…<br>Methods',
        'The survey<br>…<br>Methods' + caret,
        'Jump to the first or last line.',
      ),
      move(
        '⌥↑ / ⌥↓',
        'Move by paragraph',
        caret + 'The survey<br><br>Methods',
        'The survey' + caret + '<br><br>Methods',
        'Jump to a paragraph boundary.',
      ),
      move(
        '⇧ + arrows',
        'Extend selection',
        caret + line,
        '<mark>37</mark> of 40 marketers build tools with AI.',
        'Hold Shift and press an arrow key to select more text.',
      ),
      move(
        '⌥Delete',
        'Delete previous word',
        'I actually' + caret + ' asked 40 marketers.',
        'I ' + caret + 'asked 40 marketers.',
        'Delete the word before the caret.',
      ),
      move('⌘A', 'Select all', line, '<mark>' + line + '</mark>', 'Select all text in the focused editor.'),
      move(
        '⌘X',
        'Cut',
        'I <mark>actually </mark>asked 40 marketers.',
        'I ' + caret + 'asked 40 marketers.',
        'Move selected text to the clipboard.',
      ),
      entry(
        '⌘C',
        'Copy',
        draft('<mark>' + line + '</mark>'),
        panel('Sample clipboard', line),
        'Copy your selection without changing the draft.',
      ),
      move(
        '⌘V',
        'Paste',
        'Result · ' + caret,
        'Result · ' + line + caret,
        'Insert the clipboard contents at the caret.',
      ),
    ],
    Dialogs: [
      entry('↑ / ↓', 'Navigate commands', command, 'navigate', 'Move the highlight between commands.'),
      entry(
        'Return',
        'Run command or confirm',
        command,
        panel('Chat', 'Ask about this post…' + caret),
        'Run the highlighted command or confirm a dialog.',
      ),
      entry(
        '⌘Return',
        'Create pull request',
        push,
        panel('Sample pull request', '#42 · Update AI survey<br>✓ Open for review'),
        'In Push, submit the selected changes to GitHub.',
      ),
      entry('Esc', 'Cancel or close', command, draft(), 'Dismiss a dialog and return to writing.'),
      entry('⌘W', 'Close window', draft(), panel('Fold', 'Window closed'), 'Close the current window.'),
      entry('⌘Q', 'Quit Fold', draft(), panel('Mac desktop', 'Fold closed'), 'Quit the app.'),
    ],
  }
  let timer, current
  function play(row) {
    clearTimeout(timer)
    current = row
    openPost = 0
    for (const button of list.querySelectorAll('button'))
      button.setAttribute('aria-pressed', button.dataset.action === row.action)
    root.querySelector('.key-name').textContent = row.action
    root.querySelector('.key-cap').textContent = row.key
    root.querySelector('.key-tip').textContent = row.tip
    const finish = () => {
      if (row.after === 'library' || Object.hasOwn(views, row.after)) render(row.after)
      else render('example', 0, row.after)
      if (!matchMedia('(prefers-reduced-motion: reduce)').matches)
        sample.querySelector('.km-palette,.km-side,.km-pane').animate(
          [
            { opacity: 0.45, transform: row.after === 'library' ? 'translateX(-18px)' : 'translateY(6px)' },
            { opacity: 1, transform: 'none' },
          ],
          { duration: 300, easing: 'ease-out' },
        )
    }
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) finish()
    else {
      if (row.before === command) render(command, 0)
      else render('example', 0, row.before)
      timer = setTimeout(finish, 360)
    }
  }
  function filter() {
    const terms = search.value.toLowerCase().trim().split(/\s+/)
    const matches = []
    list.replaceChildren()
    for (const [group, rows] of Object.entries(groups)) {
      const section = document.createElement('section')
      section.innerHTML = '<h3>' + group + '</h3>'
      for (const row of rows) {
        const keys = row.key.replaceAll('⌘', 'cmd command ').replaceAll('⇧', 'shift ').replaceAll('⌥', 'option ')
        const value = [group, row.action, row.key, keys, row.tip].join(' ').toLowerCase()
        if (!terms.every((t) => value.includes(t))) continue
        matches.push(row)
        const b = document.createElement('button')
        b.dataset.action = row.action
        b.innerHTML = '<span>' + row.action + '</span><kbd>' + row.key + '</kbd>'
        b.onclick = () => play(row)
        section.append(b)
      }
      if (section.childElementCount > 1) list.append(section)
    }
    list.scrollTop = 0
    if (!matches.length) clearTimeout(timer)
    root.querySelector('.key-demo').hidden = !matches.length
    if (matches.length) play(matches[0])
    else list.textContent = 'No matching shortcuts. Try “tab” or “find”.'
  }
  search.oninput = filter
  replay.onclick = () => play(current)
  filter()
}
