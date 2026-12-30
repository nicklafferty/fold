fetch('https://api.github.com/repos/nicklafferty/fold/releases/latest', {referrerPolicy:'no-referrer'})
  .then(response => response.ok ? response.json() : null)
  .then(release => {
    if (!release || !/^v\d+\.\d+\.\d+$/.test(release.tag_name)) return
    if (release.tag_name.localeCompare('v0.9.3', 'en', {numeric:true}) < 0) return
    const zip = release.assets.find(asset => asset.name === 'Fold.zip' && asset.state === 'uploaded')
    if (!zip) return
    for (const link of document.querySelectorAll('a.cta:not(.purchase)')) {
      link.href = 'https://github.com/nicklafferty/fold/releases/download/' + release.tag_name + '/Fold.zip'
    }
    if (zip.size > 0) {
      const size = (zip.size / 1048576).toFixed(1)
      document.querySelector('#status strong').textContent = size + ' MB'
    }
  }).catch(() => {}) // Keep the latest download link when the release API is unavailable.

const handoff = document.querySelector('.handoff')
if (handoff) {
  const link = handoff.querySelector('input')
  const status = handoff.querySelector('[role=status]')
  handoff.querySelector('button').onclick = async () => {
    try {
      await navigator.clipboard.writeText(link.value)
      status.textContent = 'Link copied'
    } catch {
      link.focus()
      link.select()
      status.textContent = 'Copy the selected link to open on your Mac.'
    }
  }
  handoff.ontoggle = () => { status.textContent = '' }
}

const cleanup = document.querySelector('.cleanup-demo')
if (cleanup) {
  const draft = cleanup.querySelector('.sample-draft')
  const original = draft.cloneNode(true)
  const action = cleanup.querySelector('button')
  const count = cleanup.querySelector('.sample-heading span')
  let applied = false
  action.onclick = () => {
    applied = !applied
    if (applied) {
      draft.style.minHeight = draft.offsetHeight + 'px'
      draft.replaceChildren('I checked 48 posts to find broken links.', document.createElement('br'),
        document.createElement('br'), 'Eleven posts had no links pointing to them.')
    } else {
      draft.style.minHeight = ''
      draft.replaceChildren(...original.cloneNode(true).childNodes)
    }
    action.textContent = applied ? 'Undo' : 'Remove AI tells'
    count.textContent = applied ? '3 edits applied' : '3 phrases'
  }
}
