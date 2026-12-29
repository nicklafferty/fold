import scenes, {manualUpdate, oneClick} from './guide-examples.mjs'
import {checkPreviews} from './previews.mjs'
import { readFileSync, writeFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { strict as assert } from 'node:assert'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const read = name => readFileSync(name,'utf8')
const releases = JSON.parse(read('releases.json'))
const [version,, headline, changes,, guides] = releases[0]
const [expected, mode] = process.argv.slice(2)
assert.equal(version, expected, 'Add the new release at the top of website/releases.json')
assert.ok(read('../build.sh').includes('VERSION:-'+version+'}'), 'Update build.sh first')
assert.ok([undefined,'--notes','--check'].includes(mode))
const escape = s => s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
const date = new Intl.DateTimeFormat('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'})
// Existing releases predate the screenshot requirement. New releases must
// include a feature capture, a before/after pair, or explicitly be non-visual.
checkPreviews(!mode)
const onboarding = `<div class="fold-ui lessons">
  <div role="group" aria-label="Explore the shortcut tour">
    <button aria-pressed="true">Commands</button><button aria-pressed="false">Edit a line</button><button aria-pressed="false">Evals</button>
  </div>
  <div aria-live="polite">
    <div><strong>Find any command</strong><span>Use ↑ and ↓ to explore commands. Press Return to continue the tour.</span><div><kbd>⌘</kbd><kbd>K</kbd></div></div>
    <div hidden><strong>Edit a single line</strong><span>Select a line and ask AI for a rewrite.</span><div><kbd>⌘</kbd><kbd>K</kbd></div></div>
    <div hidden><strong>Compare AI rewrites</strong><span>Compare three responses and pick your favorite.</span><div><kbd>⌘</kbd><kbd>E</kbd></div></div>
  </div>
</div>`
const captures = []
function gallery(v, shots) {
  if (v.localeCompare('0.6.4','en',{numeric:true}) < 0 || shots === 'no-ui') return ''
  if (shots === 'updates') return manualUpdate
  if (shots === 'one-click') return oneClick
  if (shots === 'rewrite-post' || shots === 'editor-tabs' || shots === 'search-console' || shots === 'site-maintenance' || shots === 'maintenance-chat') return scenes[shots]
  if (shots === 'restart') return scenes['install-fold']
  if (shots === 'insert-embed') return scenes.commands
  if (shots === 'embeds') return scenes['preview-embeds']
  if (shots === 'spacing') {
    const example = 'I surveyed 40 marketers. Almost all of them build tools, automations, or agents with AI.'
    return '<div class="spacing-pair">'+['Before','After'].map(label =>
      `<div class="fold-ui"><strong class="accent">${label}</strong><div class="prose">${example}</div></div>`
    ).join('')+'</div>'
  }
  if (shots === 'onboarding') return onboarding
  if (shots === 'nearby') {
    return `<div class="fold-ui context-demo">
      <strong>Include with each message</strong>
      <div role="group" aria-label="Try article context options">
        <button aria-pressed="false">Selection</button>
        <button aria-pressed="true">Nearby</button>
        <button aria-pressed="false">Full post</button>
      </div>
      <div class="muted" aria-live="polite">For edits and Evals. Adds a nearby heading and up to 500 characters on each side of the first selection.</div>
    </div>`
  }
  assert.ok(Array.isArray(shots) && [1,2].includes(shots.length), 'Add release screenshots or mark a nonvisual release "no-ui"')
  const labels = shots.length === 2 ? ['before','after'] : ['feature']
  const figures = shots.map(([key, alt], index) => {
    assert.equal(key, labels[index])
    assert.ok(alt.trim())
    const path = '/releases/'+v+'/'+key+'.png'
    const data = readFileSync('public'+path)
    assert.equal(data.subarray(0,8).toString('hex'),'89504e470d0a1a0a')
    captures.push('public'+path)
    const url = path+'?theme=midnight'
    const label = key === 'feature' ? 'New in '+v : key === 'before' ? 'Before' : 'After'
    return `<figure><figcaption>${label}</figcaption><a href="${url}"><img src="${url}" loading="lazy" width="${data.readUInt32BE(16)}" height="${data.readUInt32BE(20)}" alt="${escape(alt).replaceAll('"','&quot;')}"></a></figure>`
  })
  return '<div class="captures">'+figures.join('')+'</div>'
}
const rows = releases.map(([v,day,title,items,shots],i)=>{
  assert.match(v,/^\d+\.\d+\.\d+$/)
  assert.equal(new Date(day).toISOString().slice(0,10),day)
  assert.ok(title && items.length && items.every(s=>s.trim()))
  if (i) assert.ok(releases[i-1][0].localeCompare(v,'en',{numeric:true})>0 && releases[i-1][1]>=day)
  return `<li id="v${v}"><aside><time datetime="${day}">${date.format(new Date(day))}</time>
<a href="https://github.com/nicklafferty/fold/releases/tag/v${v}">v${v} ↗</a></aside>
<section><h2>${escape(title)}</h2>${items.map(s=>'<p>'+escape(s)+'</p>').join('\n')}${gallery(v,shots)}</section></li>`
})
if (captures.length) execFileSync('swift',['check-midnight.swift',...captures],{stdio:'inherit'})
const update = (file, content) => {
  if (mode) assert.equal(read(file) === content,true,'Regenerate '+file+' with node website/release.mjs '+version)
  else writeFileSync(file,content)
}
const home = read('public/index.html').replace(/Fold [\d.]+ changelog/,'Fold '+version+' changelog')
  .replace(/<!-- refresh -->[\s\S]*?<!-- \/refresh -->/, '<!-- refresh -->'+scenes['rewrite-post']+'<!-- /refresh -->')
  .replace(/<!-- maintenance -->[\s\S]*?<!-- \/maintenance -->/, '<!-- maintenance -->'+scenes['site-maintenance']+'<!-- /maintenance -->')
  .replace(/<!-- onboarding -->[\s\S]*?<!-- \/onboarding -->/, '<!-- onboarding -->'+onboarding+'<!-- /onboarding -->')
  .replace(/\?v=\d+/g,'?v='+version.replaceAll('.',''))
update('public/version.txt', version + '\n')
update('public/index.html',home)
update('public/site.js',read('public/site.js').replace(/localeCompare\('v[\d.]+'/,"localeCompare('v"+version+"'"))
update('public/changelog.html',`<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Fold changelog | What’s new in Fold for Mac</title>
<link rel="canonical" href="https://writewithfold.com/changelog">
<link rel="icon" href="/fold.png">
<link rel="stylesheet" href="/style.css?v=${version}">
<link rel="stylesheet" href="/preview-colors.css?v=${version}">
<link rel="stylesheet" href="/previews.css?v=${version}">
<link rel="stylesheet" href="/practice.css?v=${version}">
<link rel="stylesheet" href="/changelog.css?v=${version}">
<script defer src="/onboarding.js?v=${version}"></script>
<script defer src="/practice.js?v=${version}"></script>
<script defer src="/changelog.js?v=${version}"></script>
</head><body>
<header class="loghead"><a class="logo" href="/"><img src="/fold.png" alt="" width="36" height="36">Fold</a>
<nav><a href="/">Home</a><a href="/docs">Docs</a><a class="cta" href="https://github.com/nicklafferty/fold/releases/latest/download/Fold.zip">Download for Mac ↓</a></nav></header>
<main class="log"><h1>What’s <em>new</em></h1>
<ol>${rows.join('\n')}</ol></main>
<footer><a href="/">← Back to Fold</a></footer>
<dialog id="viewer" aria-labelledby="shot-title">
<div class="viewer-tools">
<strong id="shot-title" aria-live="polite"></strong>
<button type="button" aria-label="Previous screenshot" id="prev">←</button>
<button type="button" aria-label="Next screenshot" id="next">→</button>
<button type="button" aria-label="Close screenshot" id="close" autofocus>×</button>
</div>
<img alt="">
</dialog>
</body></html>
`)
execFileSync(process.execPath,['docs.mjs'],{stdio:['ignore','ignore','inherit']})
if (mode === '--notes') console.log('## '+headline+'\n\n'+changes.map(s=>'- '+s).join('\n')+'\n\n[Full changelog](https://writewithfold.com/changelog) · [Related help](https://writewithfold.com/docs#'+guides[0]+')')
