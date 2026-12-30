;(() => {
  const $ = (q, p = document) => p.querySelector(q)
  const lab = $('.lab'),
    desk = $('#desk'),
    src = $('#source'),
    modal = $('.popup'),
    inside = $('.inside')
  const starter =
    'Out of the 40 marketers I surveyed, a total of 37 said they use AI to build tools.'
  const examples = [
    '# How marketers use AI\n\n' +
      starter +
      '\n\n## What they built\n\nOne marketer turned a weekly spreadsheet into a morning briefing. Another wrote a script to flag broken links.\n\nThe most useful tools started with a task someone was tired of doing.',
    '# Survey methods\n\nI asked 40 marketers what they built last month.\n\n- What did you make?\n- Who uses it?\n- How much time does it save?',
  ]
  const key = 'fold.sandbox.v1'
  let syncing = false,
    state = {
      posts: examples.map((text, id) => ({ text, id })),
      tabs: [0, 1],
      id: 0,
    },
    history = new Map(),
    canStore = true
  try {
    state = JSON.parse(localStorage.getItem(key)) || state
  } catch {
    canStore = false
  }
  window.addEventListener('storage', (event) => {
    if (event.key !== key || !event.newValue) return
    const updated = JSON.parse(event.newValue),
      id = state.id
    if (!updated.posts.some((post) => post.id === id)) return
    syncing = true
    state.posts = updated.posts
    if (current().text !== src.value) {
      src.value = current().text
      history.delete(id)
      render()
    }
    library()
    save()
    syncing = false
  })
  const current = () => state.posts.find((p) => p.id === state.id)
  const title = (p) =>
    p.text
      .split('\n')
      .find((t) => t.startsWith('# '))
      ?.slice(2)
      .trim() ||
    p.name ||
    'Untitled'
  function el(tag, text, cls) {
    let n = document.createElement(tag)
    if (text != null) n.textContent = text
    if (cls) n.className = cls
    return n
  }
  function button(text, fn, cls) {
    let b = el('button', text, cls)
    b.onclick = fn
    return b
  }
  function save() {
    try {
      if (!syncing) localStorage.setItem(key, JSON.stringify(state))
      canStore = true
    } catch {
      canStore = false
    }
    $('.status span').textContent = canStore
      ? 'Saved in this browser'
      : 'Session only · Export to save'
    const words = current().text.trim().split(/\s+/).filter(Boolean).length
    $('output', lab).textContent =
      words + ' words · ' + Math.max(1, Math.ceil(words / 220)) + ' min'
  }
  const stack = () => {
    if (!history.has(state.id)) history.set(state.id, { past: [], future: [] })
    return history.get(state.id)
  }
  function render() {
    const pane = $('.render')
    if (pane.hidden) return
    const allowed = new Set([
      'p',
      'strong',
      'em',
      'del',
      'code',
      'pre',
      'blockquote',
      'ul',
      'li',
      'ol',
      'hr',
      'br',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'table',
      'thead',
      'tbody',
      'tr',
      'td',
      'th',
    ])
    const template = el('template')
    template.innerHTML = marked.parse(src.value, { async: false })
    function safe(node) {
      if (node.nodeType === 3) return document.createTextNode(node.data)
      if (node.localName === 'img') return el('i', node.alt || 'Image')
      const n = allowed.has(node.localName)
        ? el(node.localName)
        : document.createDocumentFragment()
      for (const child of node.childNodes) n.append(safe(child))
      return n
    }
    pane.replaceChildren(safe(template.content))
  }
  const icon = (key) =>
    $('#lesson-icons').content.querySelector(`[data-icon="${key}"]`).cloneNode(true)
  const lessons = {
    'write-highlights': [
      'Highlights',
      'Find long sentences, passive voice and filler.',
    ],
    'live-astro': [
      'Split preview',
      'Change the Markdown and watch the preview update.',
    ],
    'inline-diff': [
      'Inline edits',
      'Refine a sentence, compare the wording and accept or reject it.',
    ],
    social: ['Social posts', 'Edit a sample post, simulate its Buffer queue and explore Insights. Nothing is sent.'],
    refresh: [
      'Refresh post',
      'Answer the audit question and edit the proposed wording.',
    ],
    evals: [
      'Compare models',
      'Hide the model names before choosing your favorite.',
    ],
    history: ['History', 'Inspect a revision and restore an earlier version.'],
    maintenance: [
      'Site maintenance',
      'Investigate lost clicks using sample Search Console data.',
    ],
    push: [
      'GitHub push',
      'Choose files for a simulated pull request. Nothing will be sent.',
    ],
    tabs: ['Post tabs', 'Switch between drafts, close a tab and reopen it.'],
    library: ['Library', 'Search across sample posts and pin a favorite.'],
  }
  const host = $('.examples', desk)
  const lessonList = el('div', null, 'lesson-list')
  let lesson = null
  let tabsOpen = ['write-highlights', 'refresh', 'social']
  if (host) {
    const label = el('div', 'Examples', 'label')
    $('.shelf', desk).before(label, lessonList)
    const browse = button('Examples', () => act('side'), 'browse')
    $('.tools [data-do=side]').after(browse)
    const saved = () => {
      try {
        return JSON.parse(localStorage.getItem('fold.lessons'))
      } catch {
        return null
      }
    }
    const ids = saved()
    if (Array.isArray(ids))
      tabsOpen = Object.keys(lessons).filter((key) => ids.includes(key))
  }
  function showLesson(key) {
    if (!host) return
    lesson = key
    if (key && !tabsOpen.includes(key)) tabsOpen.push(key)
    try {
      localStorage.setItem('fold.lessons', JSON.stringify(tabsOpen))
    } catch {}
    host.hidden = !key
    desk.classList.toggle('learning', !!key)
    if (key) {
      $('.lesson-title span', host).textContent = lessons[key][1]
      for (const item of host.querySelectorAll('[data-example]'))
        item.hidden = item.dataset.example !== key
      $('.lesson-body', host).scrollTop = 0
      if (matchMedia('(max-width:940px)').matches)
        desk.classList.remove('toggle')
    }
    library()
  }
  function lessonTabs(query, tabs) {
    if (!host) return
    lessonList.replaceChildren()
    for (const [key, [name, description]] of Object.entries(lessons)) {
      if (!(name + ' ' + description).toLowerCase().includes(query)) continue
      const b = button(
        name,
        () => showLesson(key),
        lesson === key ? 'active' : '',
      )
      b.dataset.lesson = key
      b.title = description
      const svg = icon(key)
      b.prepend(svg)
      lessonList.append(b)
    }
    if (!lessonList.childElementCount)
      lessonList.append(el('small', 'No matching examples'))
    for (const key of tabsOpen) {
      const name = lessons[key][0],
        tab = el('div', null, lesson === key ? 'active' : '')
      const select = button(name, () => showLesson(key))
      select.prepend(icon(key))
      const close = button('×', () => {
        tabsOpen = tabsOpen.filter((t) => t !== key)
        showLesson(lesson === key ? null : lesson)
      })
      close.setAttribute('aria-label', 'Close ' + name + ' example')
      tab.append(select, close)
      tabs.append(tab)
    }
  }
  let expanded = false
  function library() {
    const query = $('aside input', lab).value.trim().toLowerCase(),
      files = $('.files'),
      tabs = $('.tabs')
    files.replaceChildren()
    tabs.replaceChildren()
    const ordered = [...state.posts].sort(
      (a, b) => Number(!!b.pinned) - Number(!!a.pinned),
    )
    const visible = ordered.slice(0, 2)
    if (!visible.includes(current())) visible[1] = current()
    for (const p of query || expanded ? ordered : visible) {
      if (!title(p).toLowerCase().includes(query)) continue
      const row = el('div', null, 'file-row')
      const link = button(
        title(p),
        () => open(p.id),
        !lesson && p.id === state.id ? 'active' : '',
      )
      link.title = title(p)
      const pin = button(
        p.pinned ? '★' : '☆',
        () => {
          p.pinned = !p.pinned
          library()
          save()
        },
        'pin',
      )
      pin.setAttribute('aria-label', (p.pinned ? 'Unpin ' : 'Pin ') + title(p))
      pin.setAttribute('aria-pressed', !!p.pinned)
      row.append(link, pin)
      files.append(row)
    }
    if (!query && ordered.length > 2) {
      const toggle = button(
        expanded ? 'Show fewer' : 'Show all ' + ordered.length + ' drafts',
        () => {
          expanded = !expanded
          library()
          $('.more-drafts', files).focus({ preventScroll: true })
        },
        'more-drafts',
      )
      toggle.setAttribute('aria-expanded', expanded)
      files.append(toggle)
    }
    if (!files.childElementCount)
      files.append(el('small', 'No matching drafts'))
    for (const id of state.tabs) {
      const p = state.posts.find((p) => p.id === id),
        tab = el('div', null, !lesson && id === state.id ? 'active' : '')
      const close = button('×', () => {
        state.tabs = state.tabs.filter((x) => x !== id)
        if (!state.tabs.length) newPost()
        else if (id === state.id) open(state.tabs.at(-1))
        else {
          library()
          save()
        }
      })
      close.setAttribute('aria-label', 'Close ' + title(p))
      tab.append(
        button(title(p), () => open(id)),
        close,
      )
      tabs.append(tab)
    }
    lessonTabs(query, tabs)
    tabs.append(button('＋', () => newPost()))
    $('.tabs .active')?.scrollIntoView({
      block: 'nearest',
      inline: 'nearest',
      container: 'nearest',
    })
  }
  function open(id) {
    if (lesson) showLesson(null)
    if (matchMedia('(max-width:940px)').matches) desk.classList.remove('toggle')
    if (!state.tabs.includes(id)) state.tabs.push(id)
    state.id = id
    src.value = current().text
    src.setSelectionRange(0, 0)
    src.scrollTop = 0
    library()
    render()
    save()
  }
  function newPost(text = '', name = '') {
    const id = Date.now()
    state.posts.unshift({ id, text, name })
    open(id)
    src.focus()
  }
  function change(value, remember = true) {
    const p = current(),
      s = stack(),
      prev = title(p)
    if (remember && p.text !== value) {
      s.past.push(p.text)
      if (s.past.length > 60) s.past.shift()
      s.future = []
    }
    p.text = value
    if (src.value !== value) src.value = value
    if (prev !== title(p)) library()
    render()
    save()
  }
  function travel(back) {
    const { past, future } = stack(),
      from = back ? past : future
    if (from.length) {
      ;(back ? future : past).push(src.value)
      change(from.pop(), false)
    }
  }
  src.oninput = () => change(src.value)
  $('aside input', lab).oninput = library
  $('#loadfile').onchange = async (e) => {
    const file = e.target.files[0]
    if (file) {
      newPost(await file.text(), file.name)
      e.target.value = ''
    }
  }
  function exportFile() {
    const link = el('a')
    link.download =
      (title(current())
        .replace(/[^\p{L}\p{N} _-]/gu, '')
        .trim() || 'draft') + '.md'
    link.href = URL.createObjectURL(
      new Blob([src.value], { type: 'text/markdown;charset=utf-8' }),
    )
    link.click()
    setTimeout(() => URL.revokeObjectURL(link.href), 3000)
  }
  // Safari resizes the visual viewport independently of CSS viewport units.
  const viewport = window.visualViewport
  function fitSearch() {
    if (!modal.open || !$('.finder', modal) || !viewport) return
    modal.style.setProperty('--keyboard-height', viewport.height + 'px')
    modal.style.setProperty('--keyboard-top', viewport.offsetTop + 'px')
  }
  function popup(name, ...children) {
    $('.top strong', modal).textContent = name
    inside.replaceChildren(...children)
    if (!modal.open) modal.showModal()
    if (viewport && $('.finder', modal)) {
      fitSearch()
      viewport.addEventListener('resize', fitSearch)
      viewport.addEventListener('scroll', fitSearch)
      modal.addEventListener('close', () => {
        viewport.removeEventListener('resize', fitSearch)
        viewport.removeEventListener('scroll', fitSearch)
      }, { once: true })
    }
  }
  function replace(start, end, value) {
    change(src.value.slice(0, start) + value + src.value.slice(end))
    modal.close()
    src.focus()
    src.setSelectionRange(start, start + value.length)
  }
  function target() {
    let a = src.selectionStart,
      b = src.selectionEnd
    if (a === b) {
      const match = src.value.match(/^(?![#\s]).+$/m)
      if (!match) return null
      a = match.index
      b = a + match[0].length
    }
    return [a, b, src.value.slice(a, b)]
  }
  function compare() {
    const range = target()
    if (!range)
      return popup(
        'Compare rewrites',
        el('p', 'Write a paragraph or select text to compare.'),
        button(
          'Try a sample Eval',
          () => {
            modal.close()
            newPost('# Sample Eval\n\n' + starter)
            compare()
          },
          'solid',
        ),
      )
    const [a, b, line] = range
    const clean = line
      .replace(/\b(very|just|really|basically|actually|a total of)\s+/gi, '')
      .replace(/in order to/gi, 'to')
    const choices =
      line === starter
        ? [
            '37 of 40 marketers I surveyed use AI to build tools.',
            'I surveyed 40 marketers. All but three build tools with AI.',
            'Of the 40 marketers I surveyed, 37 build tools with AI.',
          ]
        : [
            clean,
            clean.replace(
              /, (and|but) (\w)/gi,
              (_, c, w) => '. ' + w.toUpperCase(),
            ),
            line,
          ]
    if (new Set(choices).size < 3) {
      const sampleButton = button(
        'Try a sample Eval',
        () => {
          modal.close()
          newPost('# Sample Eval\n\n' + starter)
          compare()
        },
        'solid',
      )
      return popup(
        'Blind Eval · Demo',
        el(
          'p',
          'This passage has no distinct local rewrites. Try the prepared comparison in a new tab, or edit the selection yourself.',
        ),
        sampleButton,
        button('Edit selection', edit),
      )
    }
    const cards = el('div', null, 'options'),
      answer = el('textarea'),
      apply = button(
        'Apply to draft',
        () => replace(a, b, answer.value),
        'solid',
      )
    answer.setAttribute('aria-label', 'Edit chosen rewrite')
    answer.hidden = apply.hidden = true
    let winner = -1
    const names = ['Astra', 'Opus', 'Neon']
    function draw() {
      cards.replaceChildren()
      choices.forEach((text, i) => {
        const pick = button(
          '',
          () => {
            winner = i
            answer.value = text
            answer.hidden = apply.hidden = false
            draw()
            answer.focus()
          },
          winner === i ? 'active' : '',
        )
        pick.append(
          el('strong', 'ABC'[i] + (winner >= 0 ? ' · ' + names[i] : '')),
          el('span', text),
        )
        cards.append(pick)
      })
    }
    draw()
    popup(
      'Blind Eval · Demo',
      el(
        'p',
        line === starter
          ? 'Pick a rewrite to reveal the sample model names.'
          : 'Local examples only. Edit your pick before applying. Similar options can match.',
      ),
      cards,
      answer,
      apply,
    )
  }
  function refresh() {
    const range = target()
    if (!range)
      return popup('Refresh post', el('p', 'Write a paragraph first.'))
    const [a, b, line] = range,
      question = el('textarea')
    question.placeholder = 'Add a fact or sentence to include…'
    question.setAttribute('aria-label', 'New information')
    const pair = el('div', null, 'pair'),
      plan = el('div')
    plan.append(
      el('strong', 'Check the opening'),
      el('p', line),
      el(
        'small',
        line === starter
          ? 'Lead with the count. Check whether the survey is still current.'
          : 'Does this opening still hold up? Check dates, quotes and figures.',
      ),
    )
    const right = el('div')
    right.append(el('strong', 'What has changed?'), question)
    pair.append(plan, right)
    popup(
      'Post audit · Demo',
      pair,
      button(
        'Prepare edits',
        () => {
          const edit = el('textarea')
          edit.setAttribute('aria-label', 'Suggested text')
          edit.value =
            (line === starter
              ? '37 of 40 marketers I surveyed build tools with AI.'
              : line.replace(/\b(very|really|basically)\s+/gi, '')) +
            (question.value.trim() ? '\n\n' + question.value.trim() : '')
          plan.firstChild.textContent = 'Original'
          right.replaceChildren(el('strong', 'Edit suggestion'), edit)
          popup(
            'Review refresh · Opening',
            pair,
            button('Keep original', () => modal.close()),
            button('Save & accept', () => replace(a, b, edit.value), 'solid'),
          )
        },
        'solid',
      ),
    )
  }
  function format(id) {
    const a = src.selectionStart,
      b = src.selectionEnd
    const chosen = src.value.slice(a, b)
    const [prefix, body, suffix] = {
      bold: ['**', chosen || 'bold text', '**'],
      italic: ['_', chosen || 'italic text', '_'],
      heading: [
        a && src.value[a - 1] !== '\n' ? '\n## ' : '## ',
        chosen || 'Heading',
        '',
      ],
      link: ['[', chosen || 'link text', '](https://)'],
    }[id]
    change(src.value.slice(0, a) + prefix + body + suffix + src.value.slice(b))
    src.focus()
    src.setSelectionRange(a + prefix.length, a + prefix.length + body.length)
  }
  function edit() {
    const range = target()
    if (!range)
      return popup(
        'Edit selection',
        el('p', 'Write or select a passage first.'),
      )
    const [a, b, line] = range,
      wording = el('textarea')
    wording.setAttribute('aria-label', 'Replacement wording')
    wording.value =
      line === starter
        ? '37 of the 40 marketers I surveyed use AI to build tools.'
        : line
            .replace(
              /\b(very|just|really|basically|actually|a total of)\s+/gi,
              '',
            )
            .replace(/in order to/gi, 'to')
    const left = el('div'),
      right = el('div'),
      both = el('div', null, 'pair')
    left.append(el('strong', 'Original'), el('p', line))
    right.append(el('strong', 'Edit suggestion'), wording)
    both.append(left, right)
    popup(
      'Inline edit · Local rules',
      both,
      button('Cancel', () => modal.close()),
      button('Accept', () => replace(a, b, wording.value), 'solid'),
    )
    wording.focus()
  }
  function find() {
    const needle = el('input'),
      sub = el('input'),
      count = el('p')
    needle.value = src.value.slice(src.selectionStart, src.selectionEnd)
    for (const [field, label] of [
      [needle, 'Find in this draft'],
      [sub, 'Replace with'],
    ]) {
      field.placeholder = label
      field.setAttribute('aria-label', label)
    }
    const apply = button(
      'Replace all',
      () => {
        if (needle.value) {
          change(src.value.split(needle.value).join(sub.value))
          modal.close()
          src.focus()
        }
      },
      'solid',
    )
    function matches() {
      const n = needle.value ? src.value.split(needle.value).length - 1 : 0
      count.textContent = n + ' exact ' + (n === 1 ? 'match' : 'matches')
      apply.disabled = !n
    }
    needle.oninput = matches
    matches()
    popup('Find & replace', needle, sub, count, apply)
    needle.focus()
  }
  function focusMode() {
    desk.classList.toggle('big')
    document.body.classList.toggle('immersive', desk.classList.contains('big'))
    const b = $('[data-do=focus]', desk)
    b.textContent = desk.classList.contains('big') ? 'Exit focus' : 'Focus'
    src.focus({ preventScroll: true })
  }
  function revisions() {
    const snapshots = stack().past
    if (!snapshots.length) {
      popup(
        'Draft history',
        el(
          'p',
          'Make an edit to see earlier versions here. History lasts until you reload.',
        ),
        button('Try the history example', () => {
          modal.close()
          showLesson('history')
        }),
      )
      return
    }
    const picker = el('select'),
      preview = el('pre', null, 'revision-text')
    picker.setAttribute('aria-label', 'Earlier version')
    snapshots
      .slice()
      .reverse()
      .forEach((text, i) => {
        const words = text.match(/\S+/g)?.length || 0
        const item = el(
          'option',
          i + 1 + (i ? ' edits ago' : ' edit ago') + ' · ' + words + ' words',
        )
        item.value = snapshots.length - 1 - i
        picker.append(item)
      })
    const update = () => {
      preview.textContent = snapshots[picker.value] || 'Empty draft'
    }
    picker.onchange = update
    update()
    popup(
      'Draft history',
      el(
        'p',
        'Earlier edits in this tab since you opened the page. You can undo a restore.',
      ),
      picker,
      preview,
      button(
        'Restore this version',
        () => {
          change(snapshots[picker.value])
          modal.close()
          src.focus()
        },
        'solid',
      ),
    )
  }
  function highlights() {
    // Mask Markdown targets, bare links and code without changing textarea UTF-16 offsets.
    const text = src.value.replace(
      /```[\s\S]*?```|`[^`\n]*`|\]\([^\n)]*\)|https?:\/\/\S+/gi,
      (s) => ' '.repeat(s.length),
    )
    const groups = [
      [
        'Long sentence',
        'long',
        Array.from(text.matchAll(/[^.!?\n]+[.!?]?/g)).filter(
          (m) => m[0].trim().split(/\s+/).length > 24,
        ),
      ],
      [
        'Passive voice',
        'passive',
        [
          ...text.matchAll(
            /\b(?:is|was|were|been|are|be)\s+(?:[a-z]+ed|written|built|made|given|seen|done|sent|known|shown|taken)\b/gi,
          ),
        ],
      ],
      [
        'Adverb',
        'adverb',
        [...text.matchAll(/\b[a-z]{3,}ly\b/gi)].filter(
          (m) =>
            !/^(family|apply|supply|early|only|reply|likely|daily|weekly)$/i.test(
              m[0],
            ),
        ),
      ],
      [
        'Filler',
        'filler',
        [
          ...text.matchAll(
            /\b(just|actually|really|very|basically|a total of|in order to|it is worth noting)\b/gi,
          ),
        ],
      ],
    ]
    const filters = el('div', null, 'filters'),
      list = el('div', null, 'matches')
    function display(key, matches) {
      for (const b of filters.children)
        b.setAttribute('aria-pressed', String(key === b.dataset.key))
      list.replaceChildren()
      if (!matches.length) list.append(el('p', 'No matches in this draft.'))
      for (const m of matches) {
        const start = m.index,
          end = start + m[0].length
        const row = button('', () => {
          modal.close()
          src.focus()
          src.setSelectionRange(start, end)
        })
        const mark = el('mark', src.value.slice(start, end))
        mark.style.background = 'var(--' + key + ')'
        row.append(
          src.value.slice(Math.max(0, start - 46), start),
          mark,
          src.value.slice(end, end + 46),
        )
        list.append(row)
      }
    }
    for (const [label, key, matches] of groups) {
      const b = button(label + ' · ' + matches.length, () =>
        display(key, matches),
      )
      b.dataset.key = key
      filters.append(b)
    }
    const first = groups.find((g) => g[2].length) || groups[0]
    display(first[1], first[2])
    popup(
      'Writing highlights',
      el(
        'p',
        'Local rules flag possible issues. Choose a match to select it in your draft.',
      ),
      filters,
      list,
    )
  }
  function tools() {
    const strip = el('div', null, 'formatting')
    for (const [id, label, desc] of [
      ['heading', 'H2', 'Heading'],
      ['bold', 'B', 'Bold'],
      ['italic', 'I', 'Italic'],
      ['link', '↗', 'Insert link'],
      ['edit', 'Edit selection', 'Edit selection'],
      ['find', 'Find', 'Find and replace'],
      ['focus', 'Focus', 'Focus mode'],
    ]) {
      const b = el('button', label)
      b.dataset.do = id
      b.title = desc
      b.setAttribute('aria-label', desc)
      strip.append(b)
    }
    if (host) {
      for (const [name, id] of [
        ['Highlights', 'check'],
        ['History', 'versions'],
      ]) {
        const b = el('button', name)
        b.dataset.do = id
        strip.insertBefore(b, strip.lastChild)
      }
    }
    $('.pages').before(strip)
    const meter = el('small')
    strip.append(meter)
    src.addEventListener('select', () => {
      meter.textContent =
        src.selectionEnd > src.selectionStart
          ? src.selectionEnd - src.selectionStart + ' selected'
          : ''
    })
  }
  tools()
  const commands = [
    ['Try sample Eval', 'sample'],
    ['New post', 'new'],
    ['Open Markdown file', 'import'],
    ['Write', 'write'],
    ['Split preview', 'split'],
    ['Refresh post', 'refresh'],
    ['Compare rewrites', 'eval'],
    ['Export Markdown', 'export'],
    ['Edit selection', 'edit'],
    ['Find & replace', 'find'],
    ['Focus mode', 'focus'],
    ['Insert link', 'link'],
    ['Bold', 'bold'],
    ['Italic', 'italic'],
    ['Heading', 'heading'],
    ['Undo', 'undo'],
    ['Redo', 'redo'],
  ]
  if (host)
    commands.push(
      ['Writing highlights', 'check'],
      ['Draft history', 'versions'],
    )
  function finder(node) {
    const input = $('input', node),
      hits = $('.hits', node)
    let index = 0
    function list() {
      const shortcuts = host
        ? Object.entries(lessons).map(([k, [name]]) => [
            'Example · ' + name,
            () => showLesson(k),
            'Demo',
          ])
        : []
      const rows = [
        ...commands.map(([label, id]) => [label, () => act(id), 'Command']),
        ...state.posts.map((p) => [
          title(p),
          () => {
            open(p.id)
            enter()
          },
          'Draft',
        ]),
        ...shortcuts,
      ]
      hits.replaceChildren()
      for (const [label, fn, kind] of rows
        .filter((r) =>
          input.value
            .toLowerCase()
            .trim()
            .split(/\s+/)
            .every((w) =>
              (r[0] + (r[0] === 'Compare rewrites' ? ' evals' : ''))
                .toLowerCase()
                .includes(w),
            ),
        )
        .slice(0, 7)) {
        const b = button('', () => {
          modal.close()
          fn()
        })
        b.append(el('span', label), el('small', kind))
        hits.append(b)
      }
      if (!hits.children.length)
        hits.append(el('p', 'No matches. Try “post” or “split”.'))
      index = 0
      mark()
    }
    function mark() {
      ;[...hits.children].forEach((n, i) =>
        n.classList.toggle('active', i === index),
      )
    }
    input.oninput = list
    input.onkeydown = (e) => {
      if (e.key === 'Enter') {
        e.preventDefault()
        hits.children[index]?.click()
      }
      if (['ArrowUp', 'ArrowDown'].includes(e.key)) {
        e.preventDefault()
        index =
          (index + (e.key === 'ArrowUp' ? -1 : 1) + hits.children.length) %
          hits.children.length
        mark()
        hits.children[index]?.scrollIntoView({block: 'nearest'})
      }
    }
    list()
  }
  function enter() {
    desk.scrollIntoView({ block: 'center' })
    src.focus({ preventScroll: true })
  }
  function act(id) {
    if (id === 'back') {
      showLesson(null)
      src.focus({ preventScroll: true })
      return
    }
    if (
      lesson &&
      ![
        'side',
        'close',
        'palette',
        'new',
        'import',
        'focus',
        'sample',
      ].includes(id)
    )
      showLesson(null)
    if (id === 'check') return highlights()
    if (id === 'versions') return revisions()
    if (id === 'edit') return edit()
    if (id === 'focus') return focusMode()
    if (id === 'find') return find()
    if (['bold', 'italic', 'link', 'heading'].includes(id)) return format(id)
    if (id === 'close') {
      modal.close()
      return
    }
    if (id === 'palette') {
      const node = el('div', null, 'finder')
      node.innerHTML =
        '<input type="search" aria-label="Search Fold" placeholder="Find a command or a post…" autocomplete="off"><div class="hits"></div>'
      popup('Commands and drafts', node)
      $('input', node).value = ''
      finder(node)
      $('input', node).focus()
      return
    }
    if (id === 'side') {
      desk.classList.toggle('toggle')
      return
    }
    if (id === 'sample') {
      newPost('# Sample Eval\n\n' + starter)
      return compare()
    }
    if (id === 'eval') return compare()
    if (id === 'refresh') return refresh()
    if (id === 'import') return $('#loadfile').click()
    if (id === 'export') return exportFile()
    if (id === 'new') newPost()
    if (id === 'undo' || id === 'redo') travel(id === 'undo')
    if (id === 'split' || id === 'write') {
      $('.render').hidden = id === 'write'
      for (const b of desk.querySelectorAll('.tools button'))
        b.classList.toggle('active', b.dataset.do === id)
      render()
    }
    enter()
  }
  lab.addEventListener('click', (e) => {
    const b = e.target.closest('[data-do]')
    if (b) act(b.dataset.do)
  })
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !modal.open && desk.classList.contains('big'))
      return focusMode()
    if (lesson && e.key === 'Escape' && !modal.open) {
      act('back')
      return
    }
    if (modal.open || !(e.metaKey || e.ctrlKey) || e.altKey) return
    if (lesson && e.target.closest('.lesson-body')) return
    if (
      e.target === src &&
      ['b', 'i', 'k', 'f', 'z'].includes(e.key.toLowerCase())
    ) {
      e.preventDefault()
      act(
        {
          b: 'bold',
          i: 'italic',
          k: src.selectionStart === src.selectionEnd ? 'palette' : 'edit',
          f: 'find',
          z: e.shiftKey ? 'redo' : 'undo',
        }[e.key.toLowerCase()],
      )
      return
    }
    const id = {
      k: 'palette',
      e: 'eval',
      s: 'export',
      ']': 'split',
      '[': 'write',
    }[e.key.toLowerCase()]
    if (id && (!e.target.closest('input,textarea') || e.target === src)) {
      e.preventDefault()
      act(id)
    }
  })
  function inviteEdit() {
    if (state.id !== 0 || src.value !== examples[0]) return
    const heading = src.value.split('\n', 1)[0]
    const cue = el('div', null, 'edit-cue')
    const mirror = el('span', heading)
    mirror.setAttribute('aria-hidden', 'true')
    const edit = button('Edit', () => {
      src.focus()
      src.setSelectionRange(2, heading.length)
    })
    edit.setAttribute('aria-label', 'Edit the sample title')
    edit.append(el('span', ' this title'))
    cue.append(mirror, edit)
    $('.pages', desk).prepend(cue)

    const controller = new AbortController()
    const dismiss = () => {
      cue.remove()
      controller.abort()
    }
    const { signal } = controller
    for (const event of ['focusin', 'click']) {
      desk.addEventListener(event, (e) => {
        if (!cue.contains(e.target)) dismiss()
      }, { signal })
    }
    modal.addEventListener('focusin', dismiss, { signal })
    src.addEventListener('scroll', dismiss, { signal })
    window.addEventListener('storage', dismiss, { signal })
  }
  open(state.id)
  inviteEdit()
  $('.tools [data-do=write]').classList.add('active')
  const sync = () => ($('.site img').src = $('.logo img').src)
  sync()
  new MutationObserver(sync).observe($('.logo img'), { attributes: true })
})()
