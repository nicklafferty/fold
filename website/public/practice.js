for (const scene of document.querySelectorAll('.practice')) {
  const controls = [...scene.querySelectorAll('button')]
  const panels = scene.querySelectorAll('.sample-body')
  controls.forEach(
    (button, i) =>
      (button.onclick = () => {
        controls.forEach((b, j) => b.setAttribute('aria-pressed', i === j))
        panels.forEach((panel, j) => (panel.hidden = i !== j))
      }),
  )
}
