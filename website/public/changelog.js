const viewer = document.querySelector('#viewer')
const image = viewer.querySelector('img')
let group, index, opener

function display(position) {
  index = (position + group.length) % group.length
  const shot = group[index]
  image.alt = shot.alt
  image.src = shot.src
  const version = shot.closest('li').id
  const label = shot.closest('figure').querySelector('figcaption').textContent
  viewer.querySelector('#shot-title').textContent = group.length > 1 ? version + ' · ' + label : label
  for (const button of viewer.querySelectorAll('#prev, #next')) button.hidden = group.length === 1
}

if (typeof viewer.showModal === 'function') {
  for (const link of document.querySelectorAll('.captures a')) {
    link.setAttribute('aria-haspopup', 'dialog')
    link.addEventListener('click', event => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
      event.preventDefault()
      opener = link
      group = [...link.closest('.captures').querySelectorAll('img')]
      display(group.indexOf(link.querySelector('img')))
      viewer.showModal()
    })
  }
  viewer.querySelector('#prev').onclick = () => display(index - 1)
  viewer.querySelector('#next').onclick = () => display(index + 1)
  viewer.querySelector('#close').onclick = () => viewer.close()
  viewer.onkeydown = event => {
    if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
      event.preventDefault()
      display(index + (event.key === 'ArrowLeft' ? -1 : 1))
    }
  }
  viewer.onclick = event => {
    if (event.target === viewer) viewer.close()
  }
  viewer.onclose = () => opener.focus({preventScroll:true})
}

for (const demo of document.querySelectorAll('.context-demo')) {
  const text = demo.querySelector('[aria-live]')
  const choices = demo.querySelectorAll('button')
  const descriptions = [
    'For typos or precise fixes. Only the quoted passages from the draft.',
    text.textContent,
    'For structure or consistency across sections. Sends the entire post body.'
  ]
  choices.forEach((button, i) => {
    button.onclick = () => {
      for (const choice of choices) choice.setAttribute('aria-pressed', choice === button)
      text.textContent = descriptions[i]
    }
  })
}
