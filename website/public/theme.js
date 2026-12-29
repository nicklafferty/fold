const themes = document.querySelector('.themes')
function setTheme(name) {
  const selected = themes.querySelector('[data-look="' + name + '"]')
  if (!selected) return
  document.body.dataset.theme = name
  const prefix = name === 'midnight' ? '' : '/' + name
  for (const item of themes.children)
    item.setAttribute('aria-pressed', item === selected)
  document.querySelector('.logo img').src = prefix + '/fold.png'
  document.querySelector('link[rel="icon"]').href = prefix + '/fold.png'
}
themes.hidden = false
for (const button of themes.children) {
  button.onclick = () => {
    setTheme(button.dataset.look)
    try {
      localStorage.setItem('fold.theme', button.dataset.look)
    } catch {}
  }
}
try {
  const saved = localStorage.getItem('fold.theme')
  if (saved === 'paper' || saved === 'studio') setTheme(saved)
} catch {}
