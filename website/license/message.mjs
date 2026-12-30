export function message(to, code, test = false) {
  const title = test
    ? 'Test only · This code does not activate Fold'
    : 'Your Fold license'
  const instructions =
    'On a new Mac, download Fold, open it and paste the entire code into the License code field. Click Activate. During a trial, choose Fold → Activate Fold first.'
  const keep =
    'Keep this code private. Save it in your password manager so you can use it again when you change Macs.'
  const download = 'https://writewithfold.com/'
  const recover = 'https://license.writewithfold.com/recover'
  return {
    from: { name: 'Nick', email: 'license@mail.writewithfold.com' },
    replyTo: 'nick.lafferty@gmail.com',
    to,
    subject: title,
    text: [
      title,
      code,
      instructions,
      keep,
      'Download Fold: ' + download,
      'Recover your license: ' + recover,
    ].join('\n\n'),
    html: `<div style="max-width:540px;margin:32px auto;font:16px/1.6 system-ui,sans-serif;color:#242132">
    <h1 style="font-size:26px">${title}</h1>
    <p style="font:15px/1.6 monospace;padding:18px;border-radius:10px;background:#f2eff9;word-break:break-all;user-select:all">${code}</p>
    <p>${instructions}</p><p>${keep}</p>
    <p><a href="${download}">Download Fold</a> · <a href="${recover}">Recover your license</a></p></div>`,
  }
}
