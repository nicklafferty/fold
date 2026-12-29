import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { strict as assert } from 'node:assert'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const read = name => readFileSync(name,'utf8')
const releases = JSON.parse(read('releases.json'))
const [version,, headline, changes] = releases[0]
const [expected, mode] = process.argv.slice(2)
assert.equal(version, expected, 'Add the new release at the top of website/releases.json')
assert.ok(read('../build.sh').includes('VERSION:-'+version+'}'), 'Update build.sh first')
assert.ok([undefined,'--notes','--check'].includes(mode))
const escape = s => s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
const date = new Intl.DateTimeFormat('en-US',{month:'short',day:'numeric',year:'numeric',timeZone:'UTC'})
const rows = releases.map(([v,day,title,items],i)=>{
  assert.match(v,/^\d+\.\d+\.\d+$/)
  assert.equal(new Date(day).toISOString().slice(0,10),day)
  assert.ok(title && items.length && items.every(s=>s.trim()))
  if (i) assert.ok(releases[i-1][0].localeCompare(v,'en',{numeric:true})>0 && releases[i-1][1]>=day)
  return `<li id="v${v}"><aside><time datetime="${day}">${date.format(new Date(day))}</time>
<a href="https://github.com/nicklafferty/fold/releases/tag/v${v}">v${v} ↗</a></aside>
<section><h2>${escape(title)}</h2>${items.map(s=>'<p>'+escape(s)+'</p>').join('\n')}</section></li>`
})
const update = (file, content) => {
  if (mode) assert.equal(read(file) === content,true,'Regenerate '+file+' with node website/release.mjs '+version)
  else writeFileSync(file,content)
}
const home = read('public/index.html').replace(/Fold [\d.]+ changelog/,'Fold '+version+' changelog')
  .replace(/\?v=\d+/g,'?v='+version.replaceAll('.',''))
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
<link rel="stylesheet" href="/changelog.css?v=${version}">
</head><body>
<header class="loghead"><a class="logo" href="/"><img src="/fold.png" alt="" width="36" height="36">Fold</a>
<nav><a href="/">Home</a><a class="cta" href="https://github.com/nicklafferty/fold/releases/latest/download/Fold.zip">Download for Mac ↓</a></nav></header>
<main class="log"><h1>What’s <em>new</em></h1>
<ol>${rows.join('\n')}</ol></main>
<footer><a href="/">← Back to Fold</a></footer></body></html>
`)
if (mode === '--notes') console.log('## '+headline+'\n\n'+changes.map(s=>'- '+s).join('\n')+'\n\n[Full changelog](https://writewithfold.com/changelog)')
