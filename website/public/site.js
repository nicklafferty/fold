const controls = document.querySelector('.controls')
const screenPanel = document.querySelector('#screen')
const captions = {
  evals: 'Compare rewrites from different AI models side by side and apply your favorite in one click.',
  'chat-images': 'Fix a chart headline with Codex and compare both versions before you replace the image.',
  'live-astro': 'Catch formatting issues before you publish with a live preview of your site as you type.',
  'write-highlights': 'Spot adverbs, long sentences, and passive voice so you can tighten up your writing.',
  'inline-diff': document.querySelector('figcaption').textContent,
  'voice-results': 'Find out which writing profile sounds more like you with a blind comparison of two rewrites.',
  'library': 'Find a draft across all your sites and pin it so you can pick up where you left off.',
  'push': 'Save time by sending updates to several posts in one GitHub pull request.',
  'history': 'Track your changes line by line across every document and restore an earlier version when you need it.',
}
const previews = [...document.querySelectorAll('[data-preview]')]
const zoom = document.querySelector('#zoom')
const dialog = document.querySelector('#expanded')
zoom.hidden = false
zoom.onclick = () => {
  zoom.parentElement.style.minHeight = zoom.parentElement.offsetHeight + "px"
  dialog.append(screenPanel)
  dialog.showModal()
}
dialog.querySelector('button').onclick = () => dialog.close()
dialog.onclick = event => { if (event.target === dialog) dialog.close() }
dialog.onclose = () => {
  zoom.before(screenPanel)
  zoom.parentElement.style.minHeight = ""
  zoom.focus({preventScroll:true})
}
const themes = document.querySelector('.themes')
function setTheme(name) {
  const selected = themes.querySelector('[data-look="' + name + '"]')
  if (!selected) return
  document.body.dataset.theme = name
  const prefix = name === 'midnight' ? '' : '/' + name
  for (const item of themes.children) item.setAttribute('aria-pressed', item === selected)
  document.querySelector('.logo img').src = prefix + '/fold.png'
  document.querySelector('link[rel="icon"]').href = prefix + '/fold.png'

}
controls.hidden = false
for (const button of controls.children) {
  button.onclick = () => {
    for (const item of controls.children) item.setAttribute('aria-pressed', item === button)
    const view = button.dataset.view
    for (const panel of previews) panel.hidden = panel.dataset.preview !== view
    zoom.setAttribute('aria-label', 'Enlarge ' + button.textContent.trim() + ' preview')
    document.querySelector('figcaption').textContent = captions[view]
  }
}
themes.hidden = false
for (const button of themes.children) {
  button.onclick = () => {
    setTheme(button.dataset.look)
    try { localStorage.setItem('fold.theme', button.dataset.look) } catch {}
  }
}
try {
  const saved = localStorage.getItem('fold.theme')
  if (saved === 'paper' || saved === 'studio') setTheme(saved)
} catch {}

fetch('https://api.github.com/repos/nicklafferty/fold/releases/latest', {referrerPolicy:'no-referrer'})
  .then(response => response.ok ? response.json() : null)
  .then(release => {
    if (!release || !/^v\d+\.\d+\.\d+$/.test(release.tag_name)) return
    if (release.tag_name.localeCompare('v0.6.10', 'en', {numeric:true}) < 0) return
    const zip = release.assets.find(asset => asset.name === 'Fold.zip' && asset.state === 'uploaded')
    if (!zip) return
    const link = document.querySelector('#get')
    link.href = 'https://github.com/nicklafferty/fold/releases/download/' + release.tag_name + '/Fold.zip'
    link.textContent = 'Download for Mac ↓'
    if (zip.size > 0) {
      const size = (zip.size / 1048576).toFixed(1)
      document.querySelector('#status').textContent = size + ' MB · macOS 26+ · Apple silicon'
    }
  }).catch(() => {}) // Keep the latest download link when the release API is unavailable.

// A fixed writing example. No model, user content or network request.
const sample = document.querySelector('.example')
const [cut, keep, undo] = sample.querySelectorAll('button')
const sentence = sample.querySelector('mark')
const reason = sample.querySelector('#reason')
const explanation = reason.textContent
let previous
sample.querySelector('.decision').hidden = false
function decide(remove) {
  previous = remove ? cut : keep
  sentence.hidden = remove
  sentence.classList.toggle('kept', !remove)
  reason.textContent = remove ? 'Sentence cut.' : 'Sentence kept.'
  cut.hidden = keep.hidden = true
  undo.hidden = false
  undo.focus({preventScroll: true})
}
cut.onclick = () => decide(true)
keep.onclick = () => decide(false)
undo.onclick = () => {
  sentence.hidden = cut.hidden = keep.hidden = false
  sentence.classList.remove('kept')
  reason.textContent = explanation
  undo.hidden = true
  previous.focus({preventScroll: true})
}
