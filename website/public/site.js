const controls = document.querySelector('.controls')
const screenPanel = document.querySelector('#screen')
const captions = {
  refresh: 'Answer a question, edit the suggestion and see your updated draft. This demo runs entirely in your browser.',
  evals: 'Compare rewrites from different AI models side by side and apply your favorite in one click.',
  'live-astro': 'Preview your site as you type. Choose Embeds to check X posts and YouTube clips.',
  'write-highlights': 'Spot adverbs, long sentences, and passive voice so you can tighten up your writing.',
  'inline-diff': document.querySelector('figcaption').textContent,
  'tabs': 'Press ⌘T in Fold to open another post. Switch tabs here to try it. Fold remembers your tabs and active post when you quit.',
  'library': 'Find a draft across all your sites and pin it so you can pick up where you left off.',
  'maintenance': 'Click your site name and choose Site maintenance. See which posts lost clicks and ask AI where to start.',
  'push': 'Save time by sending updates to several posts in one GitHub pull request.',
  'history': 'Track your changes line by line across every document and restore an earlier version when you need it.',
}
const previews = [...document.querySelectorAll('[data-preview]')]
controls.hidden = false
for (const button of controls.children) {
  button.onclick = () => {
    for (const item of controls.children) item.setAttribute('aria-pressed', item === button)
    const view = button.dataset.view
    for (const panel of previews) panel.hidden = panel.dataset.preview !== view
    document.querySelector('figcaption').textContent = captions[view]
  }
}
fetch('https://api.github.com/repos/nicklafferty/fold/releases/latest', {referrerPolicy:'no-referrer'})
  .then(response => response.ok ? response.json() : null)
  .then(release => {
    if (!release || !/^v\d+\.\d+\.\d+$/.test(release.tag_name)) return
    if (release.tag_name.localeCompare('v0.8.4', 'en', {numeric:true}) < 0) return
    const zip = release.assets.find(asset => asset.name === 'Fold.zip' && asset.state === 'uploaded')
    if (!zip) return
    const link = document.querySelector('#get')
    link.href = 'https://github.com/nicklafferty/fold/releases/download/' + release.tag_name + '/Fold.zip'
    link.textContent = 'Download for Mac ↓'
    if (zip.size > 0) {
      const size = (zip.size / 1048576).toFixed(1)
      document.querySelector('#status strong').textContent = size + ' MB'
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
