fetch('https://api.github.com/repos/nicklafferty/fold/releases/latest', {referrerPolicy:'no-referrer'})
  .then(response => response.ok ? response.json() : null)
  .then(release => {
    if (!release || !/^v\d+\.\d+\.\d+$/.test(release.tag_name)) return
    if (release.tag_name.localeCompare('v0.9.2', 'en', {numeric:true}) < 0) return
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
