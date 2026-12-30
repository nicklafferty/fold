fetch('https://api.github.com/repos/nicklafferty/fold/releases/latest', {referrerPolicy:'no-referrer'})
  .then(response => response.ok ? response.json() : null)
  .then(release => {
    if (!release || !/^v\d+\.\d+\.\d+$/.test(release.tag_name)) return
    if (release.tag_name.localeCompare('v0.9.9', 'en', {numeric:true}) < 0) return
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
  const action = cleanup.querySelector('button')
  const count = cleanup.querySelector('.sample-heading span')
  const choices = [...cleanup.querySelectorAll('input')]
  const marks = [...draft.querySelectorAll('mark')]
  const ending = marks[2].nextElementSibling
  let applied = false
  function render() {
    const n = choices.filter(input => input.checked).length
    choices.forEach((input, i) => {
      input.disabled = applied
      marks[i].classList.toggle('kept', !input.checked || applied)
      marks[i].hidden = applied && input.checked && i !== 1
    })
    marks[1].textContent = applied && choices[1].checked ? 'to' : 'in order to'
    ending.textContent = (marks[2].hidden ? 'Eleven' : 'eleven') + ' posts had no links pointing to them.'
    action.disabled = n === 0
    action.textContent = applied ? 'Undo' : 'Remove AI tells'
    count.textContent = n + (applied ? (n === 1 ? ' edit applied' : ' edits applied') : (n === 1 ? ' phrase' : ' phrases'))
  }
  for (const input of choices) input.onchange = render
  action.onclick = () => {
    applied = !applied
    draft.style.minHeight = applied ? draft.offsetHeight + 'px' : ''
    render()
  }
  render()
}
