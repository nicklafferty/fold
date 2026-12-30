import scenes from './guide-examples.mjs'
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync, readdirSync, existsSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const url = 'https://writewithfold.com'
const read = (f) => readFileSync(f, 'utf8')
const [version, , , , , related] = JSON.parse(read('releases.json'))[0]
const home = read('public/index.html')
const escape = (s) =>
  s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
const inline = (s) =>
  escape(s)
    .replace(/\[([^\]\n]+)\]\((https:\/\/(?:console\.cloud\.google\.com\/[a-zA-Z0-9./_-]+|publish\.buffer\.com\/settings\/api|license\.writewithfold\.com\/recover|pubmed\.ncbi\.nlm\.nih\.gov\/40601754\/|aclanthology\.org\/2025\.coling-main\.426\/|en\.wikipedia\.org\/wiki\/Wikipedia:Signs_of_AI_writing))\)/g, '<a href="$2">$1</a>')
    .replace(/`([^`]+)`/g, '<code>$1</code>')
    .replace(/(⇧?⌘(?:Return|[\w,.[\]]|[0-9]))/g, '<kbd>$1</kbd>')
const sections = {
  start: 'Getting started',
  library: 'Library and search',
  writing: 'Writing and revisions',
  preview: 'Split and preview',
  appearance: 'Appearance and shortcuts',
  models: 'AI models',
  chat: 'Chat and inline edits',
  evals: 'Evals and scorecards',
  images: 'Images and social cards',
  voice: 'Your writing voice',
  review: 'Review & Polish',
  links: 'Topic map and links',
  'local-tools': 'Decider and Jev',
  publish: 'GitHub and social publishing',
}
const categories = {
  'Set up Fold': ['start', 'library', 'appearance'],
  'Write and preview': ['writing', 'preview', 'images'],
  'Work with AI': ['models', 'chat', 'evals'],
  'Review your writing': ['voice', 'review', 'links', 'local-tools'],
  Publish: ['publish'],
}
assert.deepEqual(
  Object.values(categories).flat().sort(),
  Object.keys(sections).sort(),
)
const articles = []
const redirects = {}
for (const file of readdirSync('public/docs').sort()) {
  if (!file.endsWith('.md')) continue
  assert.match(file, /^[a-z0-9-]+\.md$/)
  const id = file.slice(0, -3)
  const text = read('public/docs/' + file)
    .replaceAll('\r\n', '\n')
    .trim()
  const match = text.match(/^---\n([\s\S]*?)\n---\n([\s\S]+)$/)
  assert(match, 'Missing front matter in ' + file)
  const field = (name) =>
    match[1].match(new RegExp('^' + name + ': *(.*)$', 'm'))?.[1].trim()
  if (field('redirect')) { redirects[id] = field('redirect'); continue }
  const title = field('title')?.replace(/^"(.*)"$/, '$1'),
    group = field('section'),
    order = Number(field('order'))
  assert(
    title && Object.hasOwn(sections, group) && Number.isFinite(order),
    'Check title, section and order in ' + file,
  )
  assert(
    !Object.hasOwn(sections, id) &&
      !['quick', 'index', 'search', 'manual'].includes(id),
    'Reserved guide slug ' + id,
  )
  const body = match[2].trim()
  const parts = body.match(
    /^## What it is\s+([\s\S]+?)\n## How it works\s+([\s\S]+?)\n## Why it[’']s helpful\s+([\s\S]+)$/,
  )
  assert(parts, 'Check guide headings in ' + file)
  const [what, how, why] = parts.slice(1).map((s) => s.trim())
  const steps = how.split(/\n+(?=\d+\. )/).map((s) => s.replace(/^\d+\. /, ''))
  assert(steps.length && /^1\. /.test(how), 'Use numbered steps in ' + file)
  if (field('source'))
    assert(
      /^[\w]+\.swift$/.test(field('source')) &&
        existsSync('../Sources/' + field('source')),
      file,
    )
  articles.push({ id, title, group, order, body, what, steps, why })
}
for (const id of Object.values(redirects)) assert(articles.some(a => a.id === id), 'Missing redirect target ' + id)
const settings = read('../Sources/Settings.swift').split('var guide: String {')[1].split('var group: SettingsGroup')[0]
for (const [, id] of settings.matchAll(/case \.\w+: return "([a-z-]+)"/g))
  assert(articles.some(a => a.id === id), 'Missing Settings guide ' + id)
const list = (group) =>
  articles
    .filter((a) => a.group === group)
    .sort((a, b) => a.order - b.order || a.title.localeCompare(b.title))
const links = {
  'rewrite-post': 'refresh',
  split: 'live-astro',
  "site-maintenance": "maintenance",
  'working-set': 'library',
  'editor-tabs': 'tabs',
  highlights: 'write-highlights',
  'revision-history': 'history',
  'inline-diff': 'inline-diff',
  'eval-comparison': 'evals',
  'batch-push': 'push',
  'social-posts': 'social',
}
const views = new Map(
  [
    ...home.matchAll(
      /  <div class="fold-ui" data-example="([\w-]+)" hidden>([\s\S]*?)\n  <\/div>/g,
    ),
  ].map((m) => [
    m[1],
    '<div class="fold-ui"><div data-preview="' +
      m[1] +
      '">' +
      m[2] +
      '</div></div>',
  ]),
)
assert.deepEqual([...views.keys()].sort(), Object.values(links).sort())
const demo = Object.fromEntries(
  Object.entries(links).map(([id, key]) => [id, views.get(key)]),
)
Object.assign(demo, scenes, { "editor-tabs": views.get("tabs") })
for (const id of Object.keys(demo))
  assert(
    articles.some((a) => a.id === id),
    'Missing demo topic ' + id,
  )
const quick = [
  [
    'First draft',
    'local-writing',
    'Choose Start writing without GitHub to open Get Started on your Mac. Press ⌘N for your next draft.',
  ],
  [
    'Existing site',
    'github-url',
    'Choose a local GitHub project or paste its repository URL. Check the suggested folders and open the library.',
  ],
  [
    'First AI edit',
    'inline-diff',
    'Connect a provider in Settings → Models. Select a sentence, press ⌘K and ask for a shorter version. Accept, refine or reject it.',
  ],
]
assert(
  Array.isArray(related) && related.length,
  'Add relevant help guide slugs as the sixth field of the new release',
)
for (const id of [...related, ...quick.map((q) => q[1])])
  assert(
    articles.some((a) => a.id === id),
    'Unknown help guide ' + id,
  )
let manual =
  '# Fold for Mac ' +
  version +
  '\n\n' +
  url +
  '/docs\n\n## Quick start\n\n' +
  quick.map(([title, id, line]) => '- **' + title + '**. ' + line).join('\n') +
  '\n'
let index =
  '# Fold for Mac\n\n> Help for Fold ' +
  version +
  ', a Markdown editor for Mac. Each guide explains what a feature does, how to use it and why it helps.\n\n## Manual\n\n- [Help center](' +
  url +
  '/docs)\n- [All guides in Markdown](' +
  url +
  '/llms-full.txt)\n'
const nav = [],
  html = []
for (const [category, groups] of Object.entries(categories)) {
  nav.push(
    `<div class="topic"><button type="button" aria-expanded="true">${escape(category)}</button><div>`,
  )
  for (const group of groups) {
    const name = sections[group]
    const guides = list(group)
    assert(guides.length, group)
    nav.push(
      `<a href="#${group}">${escape(name)}<span>${guides.length}</span></a>`,
    )
    index += '\n## ' + name + '\n\n'
    manual += '\n## ' + name + '\n'
    const rows = guides.map(({ id, title, body, what, steps, why }) => {
      index +=
        '- [' + title + '](' + url + '/docs/' + id + '.md): ' + what + '\n'
      manual +=
        '\n### ' +
        title +
        '\n\n' +
        url +
        '/docs#' +
        id +
        '\n\n' +
        body.replace(/^## /gm, '#### ') +
        '\n'
      return `<details id="${id}"><summary><span>${escape(title)}</span>${demo[id] ? '<small>Interactive</small>' : ''}</summary>
  <div class="answer"><h3>What it is</h3><p>${inline(what)}</p>
  <h3>How it works</h3><ol>${steps.map((step) => '<li>' + inline(step) + '</li>').join('')}</ol>
  ${demo[id] ? '<div class="example-ui"><h3>Try it here</h3>' + demo[id] + '</div>' : ''}
  <h3>Why it’s helpful</h3><p>${inline(why)}</p>
  <div class="tools"><a href="#${id}">Link to guide</a><a href="/docs/${id}.md" type="text/markdown">Markdown</a><button type="button" data-copy="${id}">Copy Markdown</button></div></div></details>`
    })
    html.push(
      `<section class="group" id="${group}"><div class="category">${escape(category)}</div><h2>${escape(name)}</h2>${rows.join('\n')}</section>`,
    )
  }
  nav.push('</div></div>')
}
const themes = home.match(/<div class="themes"[\s\S]*?(?=<\/header>)/)[0]
const trial = home.match(/<a class="cta" id="get"[^>]+>.*?<\/a>/)[0].replace('class="cta" id="get"', 'class="cta trial-download"')
const email = home.match(/<a href="mailto:[^"]+">Email yourself ↗<\/a>/)[0]
const markup = `<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Fold Help Center | Writing, AI edits and GitHub publishing</title>
<meta name="description" content="Get started with Fold for Mac. Search every feature, try examples and download plain Markdown guides.">
<link rel="canonical" href="${url}/docs"><link rel="icon" href="/fold.png">
<link rel="alternate" type="text/markdown" href="/fold-manual.md">
${['style', 'preview-colors', 'previews', 'demos', 'practice', 'docs'].map((f) => '<link rel="stylesheet" href="/' + f + '.css?examples=2&v=' + version + '">').join('\n')}
${['theme', 'demos', 'practice', 'docs'].map((f) => '<script defer src="/' + f + '.js?examples=2&v=' + version + '"></script>').join('\n')}
</head><body class="manual">
<header><a class="logo" href="/"><img src="/fold.png" width="36" height="36" alt="">Fold</a><a class="home" href="/docs">Docs</a>${themes}
${trial}
<button class="cta trial-mobile" popovertarget="trial-link">Try free for 7 days</button>
<div id="trial-link" popover>
<strong>Try Fold on your Mac</strong>
<p>Open this link on an Apple silicon Mac running macOS 26 or later.</p>
<input readonly aria-label="Fold download page" value="https://writewithfold.com/#get">
<button type="button">Copy link</button> ${email}
<div role="status"></div>
</div></header>
<div class="layout">
<aside><a href="#quick">Quick start</a><strong>Browse by topic</strong>${nav.join('')}<strong>For agents</strong><a href="/llms.txt">Guide index ↗</a><a href="/llms-full.txt">Full manual ↗</a></aside>
<main>
${Object.entries(redirects).map(([old, next]) => '<span hidden id="' + old + '" data-guide="' + next + '"></span>').join('')}
<div id="quick"><h1>How can we <em>help?</em></h1>
<div class="search" hidden><svg aria-hidden="true" viewBox="0 0 24 24" width="21" height="21" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="10" cy="10" r="7"/><path d="m15 15 6 6"/></svg><input id="search" aria-label="Search all guides" placeholder="Search ${articles.length} guides" type="search" autocomplete="off"><kbd>/</kbd></div>
<div class="mobile"><select aria-label="Jump to a section"><option value="quick">Quick start</option>${Object.entries(
  categories,
)
  .map(
    ([category, groups]) =>
      `<optgroup label="${escape(category)}">${groups.map((id) => '<option value="' + id + '">' + escape(sections[id]) + '</option>').join('')}</optgroup>`,
  )
  .join('')}<option value="manual">Agent resources</option></select></div>
<div class="example-toggle" hidden><label><input type="checkbox" id="only-examples"> Only show interactive examples (${Object.keys(demo).length})</label></div>
<div class="intro-doc"><h2>Quick start</h2><div class="example-ui featured">${scenes.commands}</div><div class="paths">${quick.map(([title, id, text], i) => `<div><span>0${i + 1}</span><div><a href="#${id}">${title} ↗</a><p>${inline(text)}</p></div></div>`).join('')}</div></div></div>
<div role="status" id="result"></div>
${html.join('\n')}
<section id="manual"><h2>For agents</h2><p>Use the <a href="/llms.txt">guide index</a> to find a single feature or read the <a href="/llms-full.txt">complete manual</a>. Each guide has a direct Markdown link. The files use plain text and work without JavaScript.</p><a download href="/fold-manual.md">Download Markdown ↓</a></section>
</main></div>
<footer><a href="/">Fold for Mac</a><a href="/changelog">Version ${version}</a><a href="#quick">Back to top ↑</a></footer>
</body></html>`
const ids = [...markup.matchAll(/ id="([^"]+)"/g)].map((m) => m[1])
assert.equal(new Set(ids).size, ids.length, 'Duplicate help center anchor')
for (const [, key] of (markup + home).matchAll(/href="\/docs#([^"]+)"/g))
  assert(ids.includes(key), 'Missing help center anchor ' + key)
for (const { id } of articles) {
  assert(
    markup.includes('<details id="' + id + '">') &&
      index.includes('/docs/' + id + '.md') &&
      manual.includes('/docs#' + id),
    'Missing guide in export ' + id,
  )
}
for (const [file, content] of Object.entries({
  'docs.html': markup,
  'llms.txt': index,
  'llms-full.txt': manual,
  'fold-manual.md': manual,
}))
  writeFileSync('public/' + file, content)
console.log(articles.length + ' guides, ' + Object.keys(demo).length + ' demos')
