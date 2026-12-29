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
  controls.forEach(
    (button, i) =>
      (button.onclick = () => {
        controls.forEach((b, j) => b.setAttribute('aria-pressed', i === j))
        panels.forEach((panel, j) => (panel.hidden = i !== j))
      }),
  )
}
