for (const tour of document.querySelectorAll('.lessons')) {
  const tabs = tour.querySelectorAll('button')
  const steps = tour.querySelector('[aria-live]').children
  tabs.forEach((tab, index) => {
    tab.addEventListener('click', () => {
      tabs.forEach((item, i) => {
        item.setAttribute('aria-pressed', String(i === index))
        steps[i].hidden = i !== index
      })
    })
  })
}
