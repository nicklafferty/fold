// Mounted before the gallery initializes. Keep demo state separate from real drafts.
function mountExamples() {
  const desk = document.querySelector('#desk')
  const host = document.createElement('section')
  host.className = 'examples'
  host.hidden = true
  host.innerHTML =
    '<div class="lesson-title"><span></span><button data-do="back">Back to draft</button></div><div class="lesson-body"></div>'
  desk.querySelector('.tabs').after(host)
  const body = host.querySelector('.lesson-body')
  for (const panel of document.querySelectorAll('#screen > [data-preview]')) {
    const copy = panel.cloneNode(true)
    copy.dataset.example = panel.dataset.preview
    copy.removeAttribute('data-preview')
    copy.className = 'fold-ui'
    copy.hidden = true
    body.append(copy)
  }
}
mountExamples()
