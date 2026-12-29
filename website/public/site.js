const controls = document.querySelector('.controls')
const screenImage = document.querySelector('#screen')
const captions = {
  'live-astro': 'Select text in the draft to see it highlighted in the live website preview.',
  'write-highlights': 'Choose from five palettes or pick your own colors for long sentences, passive voice, adverbs and filler.',
  'inline-diff': document.querySelector('figcaption').textContent,
  'voice-results': 'Compare two anonymous rewrites and pick the one that sounds more like you. These are sample scores.',
  'library': 'Pin posts in Working Set. Press ⌘0 to see all sites or ⌘1 through ⌘9 to switch between them.',
  'push': 'Select posts from one repository and create a pull request in Fold using your GitHub CLI sign-in.',
  'history': 'Click the clock or press ⇧⌘H to compare the exact words you changed in each save.',
  'history-diff': 'Switch to Git diff to see the lines you added and removed, with the surrounding text.'
}
controls.hidden = false
for (const button of controls.children) {
  button.onclick = () => {
    for (const item of controls.children) item.setAttribute('aria-pressed', item === button)
    const view = button.dataset.view
    screenImage.src = document.querySelector('#zoom').href = '/' + view + '.png'
    screenImage.alt = 'Fold in ' + button.textContent + ' view'
    document.querySelector('figcaption').textContent = captions[view]
  }
}
fetch('https://api.github.com/repos/nicklafferty/fold/releases/latest', {referrerPolicy:'no-referrer'})
  .then(response => response.ok ? response.json() : null)
  .then(release => {
    if (!release || !/^v\d+\.\d+\.\d+$/.test(release.tag_name)) return
    if (release.tag_name.localeCompare('v0.6.1', 'en', {numeric:true}) < 0) return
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
