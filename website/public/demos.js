if (document.querySelector('.picks')) {
  const choices = [...document.querySelectorAll('.picks button')];
  const draft = document.querySelector('.draft'),
    initial = draft.innerHTML;
  const note = document.querySelector('.verdict span'),
    reset = document.querySelector('.verdict button');
  const instruction = note.textContent;
  const models = ['GPT-6.3-Astra', 'Opus 5.6', 'Gemini Neon'];
  const letters = choices.map((b) => b.firstChild.textContent);
  choices.forEach(
    (choice, i) =>
      (choice.onclick = () => {
        choices.forEach((b, j) => {
          b.setAttribute('aria-pressed', i === j);
          b.firstChild.textContent =
            (i === j ? '✓ ' : '') + letters[j] + ' · ' + models[j];
        });
        draft.querySelector('span').textContent = 'Your draft';
        draft.lastChild.textContent = choice.lastChild.textContent;
        note.textContent = '';
        reset.hidden = false;
      }),
  );
  reset.onclick = () => {
    draft.innerHTML = initial;
    note.textContent = instruction;
    reset.hidden = true;
    choices.forEach((b, i) => {
      b.removeAttribute('aria-pressed');
      b.firstChild.textContent = letters[i];
    });
    choices[0].focus();
  };
  const groups = [
    ['write-highlights', 'live-astro', 'tabs', 'library'],
    ['refresh', 'inline-diff', 'history'],
    ['evals'],
    ['maintenance', 'push'],
  ];
  for (const view of groups.flat())
    controls.append(controls.querySelector('[data-view="' + view + '"]'));
  const phases = [...document.querySelectorAll('.phases button')];
  phases.forEach(
    (btn, i) =>
      (btn.onclick = () => {
        phases.forEach((b, j) => b.setAttribute('aria-pressed', i === j));
        for (const tab of controls.children)
          tab.hidden = !groups[i].includes(tab.dataset.view);
        controls.querySelector('[data-view="' + groups[i][0] + '"]').click();
      }),
  );
  phases[0].click();
}
(() => {
  const one = (el, q) => el.querySelector(q),
    all = (el, q) => Array.from(el.querySelectorAll(q));
  const panel = (name) => one(document, '[data-preview="' + name + '"]');
  function btn(label, fn, style = '') {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'act ' + style;
    b.textContent = label;
    b.onclick = fn;
    return b;
  }
  function bar(el, title, ...buttons) {
    const footer = one(el, '.bar:last-child');
    const hint = document.createElement('span');
    hint.className = 'hint';
    hint.textContent = title;
    footer.replaceChildren(hint, ...buttons);
    return hint;
  }
  function entry(label, value = '') {
    const input = document.createElement(
      label === 'Description' ? 'textarea' : 'input',
    );
    if (label === 'Description') input.rows = 3;
    input.className = 'entry';
    input.setAttribute('aria-label', label);
    input.placeholder = label;
    input.value = value;
    return input;
  }
  function check(el) {
    const box = document.createElement('input');
    box.type = 'checkbox';
    box.checked = true;
    const label = document.createElement('label'),
      copy = document.createElement('span');
    copy.append(...el.childNodes);
    label.append(box, copy);
    el.append(label);
    return box;
  }
  function demo(el, start) {
    if (!el) return;
    // Desk can provide a second, isolated instance of a gallery example.
    if (el.dataset.preview) {
      const copy = document.querySelector('#desk [data-example="' + el.dataset.preview + '"]');
      if (copy) demo(copy, start);
    }
    const template = el.innerHTML;
    const restart = () => {
      el.innerHTML = template;
      start(el, finish, restart);
    };
    function finish(title, content, again = 'Undo') {
      const pad = document.createElement('div');
      pad.className = 'prose pad';
      pad.setAttribute('role', 'status');
      pad.append(content);
      el.innerHTML = '<div class="bar"></div>';
      el.prepend(pad);
      bar(el, title, btn(again, restart, 'primary'));
    }
    restart();
  }
  const tour = one(document, '.lessons'),
    tabs = all(tour, 'button');
  const scenes = [
    [
      'Find a command',
      'K',
      '<div class="palette"><div>Search commands…</div><div class="picked">Model scorecard　↵</div></div>',
    ],
    [
      'Rewrite a selection',
      'K',
      '<div><del>I conducted a survey of 40 marketers.</del></div><div><ins>I surveyed 40 marketers.</ins></div>',
    ],
    [
      'Pick a rewrite',
      'E',
      '<div class="versions"><div><small>A</small>37 of 40</div><div class="winner"><small>B ✓</small>All but 3</div><div><small>C</small>93%</div></div>',
    ],
  ];
  const scene = one(tour, '[aria-live]');
  scene.className = 'scene';
  scene.removeAttribute('aria-live');
  let timer;
  function show(i, play) {
    clearTimeout(timer);
    tabs.forEach((b, j) => b.setAttribute('aria-pressed', i === j));
    const [title, key, result] = scenes[i];
    scene.innerHTML =
      '<div><kbd>⌘</kbd><kbd>' +
      key +
      '</kbd></div><strong>' +
      title +
      '</strong><div class="result">' +
      result +
      '</div>';
    if (play && i < 2) timer = setTimeout(() => show(i + 1, true), 4000);
  }
  tabs.forEach(
    (tab, i) =>
      (tab.onclick = () => {
        observer.disconnect();
        show(i, false);
      }),
  );
  const observer = new IntersectionObserver(
    ([e]) => {
      if (e.isIntersecting) {
        observer.disconnect();
        show(0, !matchMedia('(prefers-reduced-motion: reduce)').matches);
      }
    },
    { threshold: 0.55 },
  );
  show(0, false);
  observer.observe(tour);
  tour.onfocusin = () => clearTimeout(timer);
  function diff(el, finish) {
    const before = one(el, '.remove div').textContent,
      after = one(el, '.add div');
    const versions = [
      after.innerHTML,
      '<ins>37 of 40 marketers build tools, automations, or agents with AI.</ins>',
      '<ins>I surveyed 40 marketers. All but three build tools, automations, or agents with AI.</ins>',
    ];
    let i = 0;
    const hint = bar(
      el,
      'Suggested edit',
      btn('Refine', () => {
        i = (i + 1) % 3;
        after.innerHTML = versions[i];
        hint.textContent = ['Suggested edit', 'Shorter', 'Conversational'][i];
      }),
      btn('Reject', () => finish('Original kept', before)),
      btn(
        'Accept',
        () => finish('Edit accepted', after.textContent),
        'primary',
      ),
    );
  }
  const [edit, pr] = all(document, '.guide-shot');
  demo(edit, diff);
  demo(panel('inline-diff'), diff);
  // Keep the form in the DOM so Undo restores the exact choices and wording.
  function receipt(el, title, summary, groups, back) {
    const form = document.createElement('div');
    form.hidden = true;
    form.append(...el.childNodes);
    const result = document.createElement('div');
    result.className = 'receipt';
    result.innerHTML =
      '<div class="bar"><strong role="status"></strong></div><div class="pad rail"></div><div class="bar"></div>';
    one(result, 'strong').textContent = title;
    const pad = one(result, '.pad');
    for (const [heading, lines] of groups) {
      const field = document.createElement('div'),
        label = document.createElement('strong');
      field.className = 'field';
      label.textContent = heading;
      field.append(label);
      for (const line of lines) {
        const row = document.createElement('div'),
          body = document.createElement('span');
        body.append(line);
        row.append(body);
        field.append(row);
      }
      pad.append(field);
    }
    const previous = document.activeElement;
    const undo = btn(
      back,
      () => {
        el.replaceChildren(...form.childNodes);
        previous?.focus({ preventScroll: true });
      },
      'primary',
    );
    bar(result, summary, undo);
    el.replaceChildren(form, result);
    undo.focus({ preventScroll: true });
  }
  function push(el, finish) {
    const fields = all(el, '.field'),
      title = entry('Pull request title', fields[0].textContent),
      desc = entry('Description', fields[1].textContent);
    fields[0].replaceWith(title);
    fields[1].replaceWith(desc);
    const count = all(el, '.pad .muted')[1];
    const boxes = all(el, '.pr-files>div').map((row) => {
      one(row, 'span').remove();
      return check(row);
    });
    const send = btn(
      'Create pull request',
      () => {
        const files = boxes
          .filter((b) => b.checked)
          .map((b) => b.parentNode.textContent);
        const groups = [[title.value, files]];
        if (desc.value.trim()) groups.push(['Description', [desc.value]]);
        receipt(
          el,
          'Sample pull request ready',
          'Demo only · Nothing sent to GitHub',
          groups,
          'Edit request',
        );
      },
      'primary',
    );
    bar(
      el,
      'Demo only',
      btn('Cancel', () =>
        receipt(
          el,
          'Request canceled',
          'Nothing sent to GitHub',
          [[title.value, ['Your selections are saved in this preview.']]],
          'Reopen',
        ),
      ),
      send,
    );
    function update() {
      const n = boxes.filter((b) => b.checked).length;
      count.textContent = n + ' of 3 selected';
      send.disabled = !n || !title.value.trim();
      if (!title.dataset.edited)
        title.value =
          'Update ' + n + ' post' + (n === 1 ? '' : 's') + ' on Growth Circuit';
    }
    title.oninput = () => {
      title.dataset.edited = '1';
      update();
    };
    boxes.forEach((b) => (b.onchange = update));
  }
  demo(pr, push);
  demo(panel('push'), push);
  demo(one(document, '.review'), (el, finish) => {
    const rows = all(el, '.field'),
      boxes = rows.map((row) => {
        row.firstChild.textContent = row.firstChild.textContent.replace(
          '☑　',
          '',
        );
        return check(row);
      });
    const help = btn('What gets checked?', () => {
        info.hidden = !info.hidden;
      }),
      info = document.createElement('div');
    info.className = 'field';
    info.hidden = true;
    info.textContent =
      'Fold flags filler and suggests links to and from related posts.';
    one(el, '.bar span').replaceWith(help);
    one(el, '.pad').prepend(info);
    const apply = btn(
      'Apply 3 to drafts',
      () => {
        const changed = new Map();
        boxes.forEach((box, i) => {
          if (!box.checked) return;
          const file =
            i === 2
              ? 'How We Run Growth Circuit With Grok Bot'
              : 'How AI is splitting marketers into builders and tastemakers';
          const copy = one(rows[i], 'label span').cloneNode(true);
          copy.querySelector('del')?.remove();
          copy.querySelector('br')?.remove();
          copy.innerHTML = copy.innerHTML.trim();
          if (!changed.has(file)) changed.set(file, []);
          changed.get(file).push(copy);
        });
        const n = boxes.filter((b) => b.checked).length;
        receipt(
          el,
          n +
            ' edit' +
            (n === 1 ? '' : 's') +
            ' applied to ' +
            changed.size +
            ' sample draft' +
            (changed.size === 1 ? '' : 's'),
          'Ready for review in Push',
          changed,
          'Undo',
        );
      },
      'primary',
    );
    bar(el, 'Local rules', apply);
    boxes.forEach(
      (box) =>
        (box.onchange = () => {
          const n = boxes.filter((b) => b.checked).length;
          apply.textContent =
            'Apply ' +
            n +
            ' to ' +
            (boxes[2].checked && (boxes[0].checked || boxes[1].checked)
              ? 'drafts'
              : 'draft');
          apply.disabled = !n;
        }),
    );
  });
  demo(panel('write-highlights'), (el) => {
    const key = one(el, '.key');
    for (const [i, name] of ['long', 'passive', 'adverb', 'filler'].entries()) {
      const label = key.children[i + 1],
        marks = all(el, '.prose .' + name);
      let pos = 0;
      const button = btn(label.textContent, () => {
        all(el, '.spot').forEach((m) => m.classList.remove('spot'));
        marks[pos].classList.add('spot');
        pos = (pos + 1) % marks.length;
      });
      button.style.setProperty('--swatch', 'var(--' + name + ')');
      label.replaceWith(button);
    }
  });
  demo(panel('evals'), (el, finish) => {
    const cols = all(el, '.columns>div');
    const names = cols.map((c) => one(c, 'strong').textContent);
    let blind = false;
    const toggle = btn('Hide models', () => {
      blind = !blind;
      toggle.textContent = blind ? 'Show models' : 'Hide models';
      cols.forEach(
        (c, i) =>
          (one(c, 'strong').textContent = blind ? names[i][0] : names[i]),
      );
    });
    one(el, '.bar span').replaceWith(toggle);
    cols.forEach((c, i) =>
      one(c, '.primary').replaceWith(
        btn(
          'Pick ' + names[i][0],
          () => finish(names[i], one(c, '.prose').textContent, 'Compare again'),
          'primary',
        ),
      ),
    );
  });
  demo(panel('live-astro'), (el, finish, restart) => {
    const source = one(el, '.prose'),
      preview = one(el, '.webpage'),
      title = one(el, '.heading');
    one(el, '.bar').replaceChildren(
      'Edit the text to preview it live',
      btn('Reset', restart),
    );
    source.textContent = source.innerHTML.replaceAll('<br>', '\n');
    source.contentEditable = 'plaintext-only';
    source.setAttribute('aria-label', 'Edit sample Markdown');
    source.oninput = () => {
      preview.replaceChildren(title.cloneNode(true));
      for (const line of source.innerText.split('\n').filter(Boolean)) {
        const h = line.startsWith('## '),
          block = document.createElement(h ? 'strong' : 'div');
        if (h) block.className = 'heading';
        for (const [i, part] of (h ? line.slice(3) : line)
          .split('**')
          .entries()) {
          if (i % 2) {
            const b = document.createElement('strong');
            b.textContent = part;
            block.append(b);
          } else block.append(part);
        }
        preview.append(block);
      }
    };
  });
  demo(panel('tabs'), (el) => {
    const strip = one(el, '.post-strip');
    const pages = all(el, '.post-page');
    const open = [...pages];
    const closed = [];
    function render(active, focus = false) {
      strip.replaceChildren();
      for (const page of pages) page.hidden = page !== active;
      for (const [i, page] of open.entries()) {
        const title = one(page, 'strong').textContent;
        const item = document.createElement('div');
        const select = btn(title, () => render(page, true));
        select.setAttribute('aria-pressed', page === active);
        item.append(select);
        if (open.length > 1) {
          const close = btn('×', () => {
            closed.push(open.splice(i, 1)[0]);
            render(page === active ? open[i] || open[i - 1] : active, true);
          });
          close.setAttribute('aria-label', 'Close ' + title);
          item.append(close);
        }
        strip.append(item);
        if (focus && page === active) select.focus({preventScroll: true});
      }
      if (closed.length) strip.append(btn('Reopen tab', () => {
        const page = closed.pop();
        open.push(page);
        render(page, true);
      }));
    }
    render(open[0]);
  });
  demo(panel('library'), (el) => {
    const rail = one(el, '.rail'),
      search = entry('Search all sites');
    search.type = 'search';
    search.autocomplete = 'off';
    const posts = [rail.children[4], rail.children[5], rail.children[7]].map(
      (n) => n.textContent,
    );
    const text = one(el, '.prose'),
      bodies = [
        text.innerHTML,
        'We use Grok Bot to run Growth Circuit.',
        'A guide to marketing workshops and demo nights in NYC.',
      ];
    rail.replaceChildren(search);
    let pinned = 0,
      active = 0;
    const pin = btn('Unpin', () => {
      pinned = pinned === active ? -1 : active;
      render();
    });
    text.after(pin);
    function render() {
      while (search.nextSibling) search.nextSibling.remove();
      posts
        .map((_, i) => i)
        .sort((a, b) => Number(b === pinned) - Number(a === pinned))
        .forEach((i) => {
          if (!posts[i].toLowerCase().includes(search.value.toLowerCase()))
            return;
          const row = btn(
            (i === pinned ? 'Pinned · ' : '') + posts[i],
            () => {
              active = i;
              render();
            },
            'row',
          );
          row.setAttribute('aria-pressed', active === i);
          rail.append(row);
        });
      if (!rail.querySelector('button')) rail.append('No posts found');
      one(el, '.heading').textContent = posts[active];
      text.innerHTML = bodies[active];
      pin.textContent = active === pinned ? 'Unpin' : 'Pin post';
    }
    search.onkeydown = event => {
      if (event.key !== 'Escape' || event.isComposing || !search.value) return;
      event.preventDefault();
      search.value = '';
      render();
    };
    search.oninput = render;
    render();
  });
  demo(panel('history'), (el, finish) => {
    const rail = one(el, '.rail'),
      text = one(el, '.prose'),
      versions = [
        'I reread 17 podcast interviews.',
        'I also went back through 17 podcast interviews.',
        'I reviewed interviews from my podcast.',
        'I listened to my podcast again.',
      ];
    let index = 0,
      git = false;
    const mode = btn('Git diff', () => {
      git = !git;
      render();
    });
    one(el, '.bar').replaceChildren('Revision history', mode);
    const rows = all(rail, 'div').map((d, i) =>
      btn(
        d.firstChild.textContent,
        () => {
          index = i;
          render();
        },
        'row',
      ),
    );
    rail.replaceChildren(...rows);
    one(el, '.columns .accent').replaceWith(
      btn(
        'Restore earlier version',
        () => finish('Version restored', versions[index + 1]),
        'primary',
      ),
    );
    function render() {
      mode.textContent = git ? 'Changes' : 'Git diff';
      rows.forEach((row, i) => row.setAttribute('aria-pressed', i === index));
      text.innerHTML =
        (git ? '@@ -1 +1 @@<br>− ' : '') +
        '<del>' +
        versions[index + 1] +
        '</del><br><br>' +
        (git ? '+ ' : '') +
        '<ins>' +
        versions[index] +
        '</ins>';
    }
    render();
  });
  demo(one(document, '.sites'), (el) => {
    const names = all(el, 'div').slice(0, 3).map(row => row.firstChild.textContent.trim());
    const original = [...names];
    let selected = 0;
    function render(editing = -1) {
      el.replaceChildren();
      names.forEach((name, i) => {
        const row = document.createElement('section');
        if (editing === i) {
          const input = entry('Site name', name);
          const finish = (value) => {
            if (!value.trim()) return;
            names[i] = value.trim();
            render();
            el.querySelectorAll('.rename')[i - 1].focus();
          };
          input.addEventListener('keydown', event => {
            if (event.key === 'Enter') { event.preventDefault(); finish(input.value); }
            if (event.key === 'Escape') finish(name);
          });
          row.append(input, btn('Reset', () => finish(original[i])),
            btn('Cancel', () => finish(name)), btn('Save', () => finish(input.value), 'primary'));
          el.append(row);
          input.focus();
          input.select();
          return;
        }
        const select = btn(name, () => {
          selected = i;
          render();
          el.querySelectorAll('.row')[i].focus();
        }, 'row');
        select.setAttribute('aria-pressed', String(selected === i));
        const hotkey = document.createElement('span');
        hotkey.textContent = '⌘' + i;
        select.append(hotkey);
        row.append(select);
        if (i) {
          const rename = btn('✎', () => render(i), 'rename');
          rename.setAttribute('aria-label', 'Rename ' + name);
          rename.title = 'Rename site';
          row.append(rename);
        }
        el.append(row);
      });
    }
    render();
  });
})();
