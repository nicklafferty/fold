;(() => {
  const search = document.querySelector('#search')
  const groups = [...document.querySelectorAll('.group')]
  const sidebar = [...document.querySelectorAll('aside a[href^="#"]')]
  const picker = document.querySelector('.mobile select')
  const status = document.querySelector('#result')
  const clean = (s) =>
    s
      .toLowerCase()
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .replaceAll('command', 'cmd')
      .replaceAll('⌘', 'cmd')
      .replace(/cmd\s*\+?\s*/g, 'cmd')
      .replace(/[-/]/g, ' ')
  const rows = groups.flatMap((group) =>
    [...group.querySelectorAll('details')].map((el) => ({
      el,
      text: clean(
        [
          el.id,
          group.querySelector('h2').textContent,
          ...[...el.querySelectorAll('summary, .answer>p, li')].map(
            (n) => n.textContent,
          ),
        ].join(' '),
      ),
    })),
  )
  const examples = document.querySelector('#only-examples')
  examples.closest('.example-toggle').hidden = false
  examples.onchange = filter
  const topics = [...document.querySelectorAll('.topic')]
  for (const topic of topics) {
    const b = topic.querySelector('button')
    b.onclick = () =>
      b.setAttribute(
        'aria-expanded',
        b.getAttribute('aria-expanded') !== 'true',
      )
    b.setAttribute('aria-expanded', topic === topics[0])
  }
  function filter() {
    const terms = clean(search.value).trim().split(/\s+/).filter(Boolean)
    document.querySelector('.intro-doc').hidden =
      !!terms.length || examples.checked
    document.querySelector('#manual').hidden =
      !!terms.length || examples.checked
    let count = 0
    for (const row of rows) {
      row.el.hidden =
        (examples.checked && !row.el.querySelector('.example-ui')) ||
        !terms.every((t) => row.text.includes(t))
      if (!row.el.hidden) count++
    }
    for (const group of groups)
      group.hidden = !group.querySelector('details:not([hidden])')
    status.textContent =
      !terms.length && !examples.checked
        ? ''
        : count
          ? count + ' matching guide' + (count === 1 ? '' : 's')
          : 'No matches. Try a shorter phrase, such as “model” or “push”.'
  }
  function current(id) {
    sidebar.forEach((a) =>
      a.hash === '#' + id
        ? a.setAttribute('aria-current', 'location')
        : a.removeAttribute('aria-current'),
    )
    picker.value = id
  }
  function go(id) {
    id = document.getElementById(id)?.dataset.guide || id
    const el = document.getElementById(id)
    if (!el) return
    if (
      id === 'quick' ||
      id === 'manual' ||
      el.hidden ||
      el.closest('.group')?.hidden
    )
      examples.checked = false
    search.value = ''
    filter()
    if (el.matches('details')) el.open = true
    el.scrollIntoView({ block: 'start' })
    current(el.closest('.group')?.id || id)
    sidebar
      .find((a) => a.hasAttribute('aria-current'))
      ?.closest('.topic')
      ?.querySelector('button')
      .setAttribute('aria-expanded', true)
  }
  search.parentElement.hidden = false
  search.oninput = filter
  document.addEventListener('keydown', (e) => {
    if (e.target === search && e.key === 'Enter') {
      e.preventDefault()
      const first = rows.find((r) => !r.el.hidden)
      if (first) {
        location.hash = first.el.id
        go(first.el.id)
        first.el.querySelector('summary').focus({ preventScroll: true })
      }
      return
    }
    if (
      e.key === '/' &&
      !e.metaKey &&
      !e.ctrlKey &&
      !e.altKey &&
      !e.target.closest('input,textarea,select,[contenteditable]')
    ) {
      e.preventDefault()
      search.focus()
      search.select()
      search.scrollIntoView({ block: 'center' })
    }
  })
  document.addEventListener('click', async (e) => {
    const link = e.target.closest('a[href^="#"]')
    if (link) go(link.hash.slice(1))
    const b = e.target.closest('[data-copy]')
    if (!b) return
    try {
      const response = await fetch('/docs/' + b.dataset.copy + '.md')
      if (!response.ok) throw Error()
      await navigator.clipboard.writeText(await response.text())
      b.textContent = 'Copied'
    } catch {
      b.textContent = 'Use the Markdown link'
    }
    setTimeout(() => (b.textContent = 'Copy Markdown'), 2500)
  })
  picker.onchange = () => {
    location.hash = picker.value
    go(picker.value)
  }
  window.addEventListener('hashchange', () =>
    go(location.hash.slice(1) || 'quick'),
  )
  if (location.hash) go(location.hash.slice(1))
  else current('quick')
  const observer = new IntersectionObserver(
    (entries) => {
      for (const e of entries) if (e.isIntersecting) current(e.target.id)
    },
    { rootMargin: '-5% 0px -84% 0px' },
  )
  for (const target of document.querySelectorAll('.group,#manual,#quick'))
    observer.observe(target)
})()

const trialLink = document.querySelector('#trial-link')
if (trialLink) {
  const input = trialLink.querySelector('input')
  const status = trialLink.querySelector('[role=status]')
  trialLink.ontoggle = () => { status.textContent = '' }
  trialLink.querySelector('button').onclick = async () => {
    try {
      await navigator.clipboard.writeText(input.value)
      status.textContent = 'Link copied'
    } catch {
      input.focus()
      input.select()
      status.textContent = 'Copy this link to open on your Mac.'
    }
  }
}
