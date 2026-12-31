for (const scene of document.querySelectorAll('.practice')) {
  const controls = [...scene.querySelectorAll('.practice-head button')]
  const panels = scene.querySelectorAll('.sample-body')
  scene.querySelector('.install-dot')?.addEventListener('click', () => {
    controls[1].click()
    controls[1].focus({preventScroll: true})
  })
  for (const button of scene.querySelectorAll('[data-step]')) {
    button.onclick = () => {
      const tab = controls[Number(button.dataset.step)]
      tab.click()
      tab.focus({preventScroll: true})
    }
  }
  const social = scene.querySelector('[data-social-copy]')
  if (social) {
    const sync = () => scene.querySelectorAll('[data-social-result]').forEach(p => p.textContent = social.value)
    social.addEventListener('input', sync)
    for (const button of scene.querySelectorAll('[data-opening]')) {
      button.addEventListener('click', () => {
        social.value = button.previousElementSibling.textContent
        sync()
      })
    }
    const style = scene.querySelector('[data-art-style]')
    if (style) style.onclick = () => scene.querySelector('[data-art-card]').classList.toggle('inverse')
    sync()
  }
  const count = scene.querySelector('[data-count]')
  if (count) {
    const wording = scene.querySelector('[data-wording]')
    const result = scene.querySelector('[data-result]')
    const original = scene.querySelector('.refresh-pair p')
    let previous
    function update() {
      if (count.value !== previous) {
        wording.value = count.value + ' of the 40 marketers I surveyed ' + (count.valueAsNumber === 1 ? 'uses' : 'use') + ' AI to build tools.'
        previous = count.value
      }
      result.textContent = wording.value
    }
    update()
    scene.addEventListener('click', event => {
      const button = event.target.closest('button')
      if (!button) return
      const step = Number(button.dataset.step ?? controls.indexOf(button))
      if (step === 0 && button.hasAttribute("data-step")) { count.value = count.defaultValue; previous = undefined; update() }
      if (step < 1) return
      if (!count.checkValidity()) {
        controls[0].click()
        count.reportValidity()
        event.stopPropagation()
        return
      }
      update()
      if (button.hasAttribute('data-original')) result.textContent = original.textContent
      else if (step === 2 && !wording.value.trim()) {
        controls[1].click()
        wording.focus()
        event.stopPropagation()
      }
    }, true)
  }
  controls.forEach(
    (button, i) =>
      (button.onclick = () => {
        controls.forEach((b, j) => b.setAttribute('aria-pressed', i === j))
        panels.forEach((panel, j) => (panel.hidden = i !== j))
      }),
  )
}

for (const preview of document.querySelectorAll('.tell-preview')) {
  const button = preview.querySelector('button')
  const show = open => button.setAttribute('aria-expanded', String(open))
  preview.onpointerenter = event => { if (event.pointerType === 'mouse') show(true) }
  preview.onpointerleave = event => { if (event.pointerType === 'mouse') show(false) }
  button.onclick = () => {
    button.focus({preventScroll: true})
    show(button.getAttribute('aria-expanded') !== 'true')
  }
  button.onblur = () => show(false)
  button.onkeydown = event => { if (event.key === 'Escape') show(false) }
}
