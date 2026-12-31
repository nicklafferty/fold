// Each example plays only in the sample pane. Leave browser and clipboard keys alone.
{
  const root = document.querySelector('#shortcuts')
  const title = 'How marketers use AI'
  const line = '37 of 40 marketers build tools with AI.'
  const caret = '<i></i>'
  const panel = (label, body) => '<small>'+label+'</small>'+body
  const draft = (text=line) => panel(title, text)
  const menu = (first, second) => '<mark>'+first+'</mark><br>'+second
  const command = panel('Search commands', menu('Ask AI about this post','Remove AI writing'))
  const site = panel('All sites', 'My blog<br>Field notes')
  const push = panel('New pull request', '✓ '+title+'<br><mark>Create pull request</mark>')
  const find = n => panel('Find “tools” · '+n+' of 2', (n===1?'<mark>Tools</mark>':'Tools')+' for work<br>37 marketers build '+(n===2?'<mark>tools</mark>':'tools')+'.')
  const entry = (key, action, before, after, tip) => ({key,action,before,after,tip})
  const move = (key,action,from,to,tip) => entry(key,action,draft(from),draft(to),tip)
  const groups = {
    Workspace: [
      entry('⌘]', 'Split preview', draft('## The result<br>'+line), '<div class="halves"><div>'+panel('Write','## The result<br>'+line)+'</div><div>'+panel('Preview','<strong>The result</strong><br>'+line)+'</div></div>', 'Open your draft and website preview side by side at equal widths.'),
      entry('⌘[','Write',panel('Write · Preview','## The result'),draft('## The result<br>'+line),'Return to a full-width editor.'),
      entry('⌘B','Toggle sidebar',draft(),'<div class="halves"><div>'+panel('Library',menu('AI survey','Field notes'))+'</div><div>'+draft()+'</div></div>','Show or hide the library.'),
      entry('⌘T','New tab',draft(),panel('Open post in new tab · survey',menu('AI survey','Survey methods')),'Search your library and press Return to open another post.'),
      entry('⌘K','Commands or quote selection',draft(),command,'With text selected, quote it in chat. Otherwise search commands and posts.'),
      entry('⌘E','Compare AI edits',draft('<mark>'+line+'</mark>'),panel('Compare rewrites', 'A · 37 of 40 marketers build AI tools.<br>B · I asked 40 marketers. 37 build tools with AI.'),'Compare rewrites of the selection or current paragraph.'),
      entry('⌘P','Review changes in Push',draft(),push,'Review your changes before creating a pull request.'),
      entry('⌘,','Settings',draft(),panel('Writing settings',menu('Highlights','Keyboard shortcuts')),'Adjust your writing preferences and review all shortcuts.')
    ],
    Sites: [
      entry('⌘0','All sites',draft(),site,'Browse posts across your sites.'),
      entry('⌘1–9','Switch sites',site,panel('Site 2 · Field notes',menu('Research notes','Interviews')),'Use a site’s number in the website switcher. This example uses ⌘2.'),
      entry('⇧⌘O','Add website',site,panel('Add new website','<mark>Select folder</mark><br>Or enter a GitHub URL'),'Connect a local folder or a GitHub repository.'),
      entry('⌘R','Refresh from GitHub',panel('My blog','Last checked yesterday'),panel('My blog','✓ Up to date with GitHub'),'Fetch the latest changes from GitHub.')
    ],
    Writing: [
      entry('⌘N','New post',draft(),panel('New post','Title '+caret+'<br>Draft'),'Start a new article.'),
      entry('⌘S','Save revision',draft(),panel('Revision saved · Just now',line),'Save a local revision you can revisit.'),
      entry('⇧⌘H','Revision history',draft(),panel('Revision history',menu('Today · 9:30 AM','Yesterday · 2:10 PM')),'Compare this draft with earlier versions.'),
      entry('⌘Return','Send chat message',panel('Chat','Shorten this paragraph.'+caret),panel('You · Sent','Shorten this paragraph.'),'Send the message in the focused chat.'),
      move('⌘Z','Undo edit',line,'I asked 40 marketers.','Undo your last edit or local review change.'),
      move('⇧⌘Z','Redo edit','I asked 40 marketers.',line,'Restore the edit you just undid.'),
      entry('⌘F','Find in editor',draft(),find(1),'Look for a phrase in this draft.'),
      entry('⌘G','Next match',find(1),find(2),'Jump to the next match.'),
      entry('⇧⌘G','Previous match',find(2),find(1),'Jump back to the previous match.'),
      entry('⇧⌘F','Find across site',draft(),panel('Find & replace · “tools”',menu('AI survey · 2 matches','Field notes · 1 match')),'Find text across files and preview replacements.')
    ],
    'Text editing': [
      move('⌥← / ⌥→','Move by word',caret+line,'37 '+caret+'of 40 marketers build tools with AI.','Move one word left or right.'),
      move('⌘← / ⌘→','Start or end of line','37 '+caret+'of 40 marketers', '37 of 40 marketers'+caret,'Jump to either edge of a line.'),
      move('⌘↑ / ⌘↓','Start or end of document',caret+'The survey<br>…<br>Methods','The survey<br>…<br>Methods'+caret,'Jump to the first or last line.'),
      move('⌥↑ / ⌥↓','Move by paragraph',caret+'The survey<br><br>Methods','The survey'+caret+'<br><br>Methods','Jump to a paragraph boundary.'),
      move('⇧ + arrows','Extend selection',caret+line,'<mark>37</mark> of 40 marketers build tools with AI.','Hold Shift and press an arrow key to select more text.'),
      move('⌥Delete','Delete previous word','I actually'+caret+' asked 40 marketers.','I '+caret+'asked 40 marketers.','Delete the word before the caret.'),
      move('⌘A','Select all',line,'<mark>'+line+'</mark>','Select all text in the focused editor.'),
      move('⌘X','Cut','I <mark>actually </mark>asked 40 marketers.', 'I '+caret+'asked 40 marketers.','Move selected text to the clipboard.'),
      entry('⌘C','Copy',draft('<mark>'+line+'</mark>'),panel('Sample clipboard',line),'Copy your selection without changing the draft.'),
      move('⌘V','Paste','Result · '+caret,'Result · '+line+caret,'Insert the clipboard contents at the caret.')
    ],
    Dialogs: [
      entry('↑ / ↓','Navigate commands',command,panel('Search commands','Ask AI about this post<br><mark>Remove AI writing</mark>'),'Move the highlight between commands.'),
      entry('Return','Run command or confirm',command,panel('Chat','Ask about this post…'+caret),'Run the highlighted command or confirm a dialog.'),
      entry('⌘Return','Create pull request',push,panel('Sample pull request','#42 · Update AI survey<br>✓ Open for review'),'In Push, submit the selected changes to GitHub.'),
      entry('Esc','Cancel or close',command,draft(),'Dismiss a dialog and return to writing.'),
      entry('⌘W','Close window',draft(),panel('Fold','Window closed'),'Close the current window.'),
      entry('⌘Q','Quit Fold',draft(),panel('Mac desktop','Fold closed'),'Quit the app.')
    ]
  }
  const list = root.querySelector('.key-list'), search = root.querySelector('input')
  const sample = root.querySelector('.key-sample'), replay = root.querySelector('.key-replay')
  let timer, current
  function play(row) {
    clearTimeout(timer)
    current = row
    for(const button of list.querySelectorAll('button')) button.setAttribute('aria-pressed',button.dataset.action===row.action)
    root.querySelector('.key-name').textContent = row.action
    root.querySelector('.key-cap').textContent = row.key
    root.querySelector('.key-tip').textContent = row.tip
    const finish = () => {
      sample.innerHTML = row.after
      if (!matchMedia('(prefers-reduced-motion: reduce)').matches) sample.animate([{opacity:.45},{opacity:1}],{duration:320})
    }
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) finish()
    else { sample.innerHTML = row.before; timer = setTimeout(finish,650) }
  }
  function filter(){
    const terms = search.value.toLowerCase().trim().split(/\s+/)
    const matches = []
    list.replaceChildren()
    for(const [group,rows] of Object.entries(groups)){
      const section = document.createElement('section')
      section.innerHTML = '<h3>'+group+'</h3>'
      for(const row of rows){
        const keys = row.key.replaceAll('⌘','cmd command ').replaceAll('⇧','shift ').replaceAll('⌥','option ')
        const value = [group,row.action,row.key,keys,row.tip].join(' ').toLowerCase()
        if (!terms.every(t=>value.includes(t))) continue
        matches.push(row)
        const b = document.createElement('button')
        b.dataset.action = row.action
        b.innerHTML = '<span>'+row.action+'</span><kbd>'+row.key+'</kbd>'
        b.onclick = ()=>play(row)
        section.append(b)
      }
      if(section.childElementCount>1) list.append(section)
    }
    list.scrollTop=0
    root.querySelector('.key-demo').hidden = !matches.length
    if(matches.length) play(matches[0])
    else list.textContent='No matching shortcuts. Try “tab” or “find”.'
  }
  search.oninput=filter
  replay.onclick=()=>play(current)
  filter()
}
