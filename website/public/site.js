const controls = document.querySelector('.controls')
const screenImage = document.querySelector('#screen')
const captions = {
  'live-hugo': document.querySelector('figcaption').textContent,
  'write-highlights': 'Spot long sentences, passive voice and filler as you write.',
  'chat-quote': 'Select a passage and press ⌘ K to bring it into chat.',
  'voice-results': 'See which version of your voice profile won each blind comparison.',
  'git-diff': 'Review additions and cuts before pushing to a branch.'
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
    if (!release.assets.some(asset => asset.name === 'Fold.zip' && asset.state === 'uploaded')) return
    const link = document.querySelector('#get')
    link.href = 'https://github.com/nicklafferty/fold/releases/download/' + release.tag_name + '/Fold.zip'
    link.textContent = 'Download for Mac ↓'
    document.querySelector('#status').textContent = release.tag_name + ' · macOS 26+ · Apple silicon'
  }).catch(() => {}) // Keep the source link when the release API is unavailable.
