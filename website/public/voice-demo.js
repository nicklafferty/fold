(() => {
  const demo = document.querySelector('#voice-demo')
  const choices = [...demo.querySelectorAll('button[data-edit]')]
  const output = demo.querySelector('blockquote')
  const explanation = demo.querySelector('output')
  const reset = demo.querySelector('[data-reset]')
  function update() {
    const [first, count, detail] = choices.map(button => button.getAttribute('aria-pressed') === 'true')
    const subject = first ? 'I surveyed 40 marketers.' : 'A total of 40 marketers participated in the survey.'
    const stat = count ? '37 of them' : 'The vast majority of them'
    output.textContent = subject + ' ' + stat + ' use AI to ' + (detail ? 'build tools, automations, or agents.' : 'improve their workflows.')
    const active = [first, count, detail].filter(Boolean).length
    explanation.textContent = active === 3 ? 'Three edits. Now you know who asked, how many answered and what they built.' : active ? active + ' of 3 edits applied' : 'Pick a preference to change the draft.'
    reset.disabled = active === 0
  }
  for (const button of choices) button.onclick = () => {
    button.setAttribute('aria-pressed', String(button.getAttribute('aria-pressed') !== 'true'))
    update()
  }
  reset.onclick = () => {
    for (const button of choices) button.setAttribute('aria-pressed', 'false')
    update()
    choices[0].focus()
  }
  update()
})()
