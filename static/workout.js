(() => {
  const el = id => document.getElementById(id);
  const root = el('wo');
  if (!root) return;
  const KEY = 'kd-live-' + root.dataset.user;
  const keep = () => { try { localStorage.setItem(KEY, JSON.stringify(state)); } catch {} };
  const forget = () => { try { localStorage.removeItem(KEY); } catch {} };
  const now = () => Date.now();
  const clock = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
  const make = (tag, props = {}, ...children) => {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children);
    return node;
  };
  // lopende sessie (gestart op de agenda) laten zien
  const sessionKey = 'kd-sessie-' + root.dataset.user;
  const showSession = () => {
    let run = null;
    try { run = JSON.parse(localStorage.getItem(sessionKey)); } catch {}
    el('wo-sessie').hidden = !run;
    if (run) el('wo-sessie').textContent = '● ' + clock((Date.now() - run.start) / 1000).replace(/^(\d+):/, (m, a) => a);
  };
  setInterval(showSession, 1000);
  showSession();
  // routines en oefeningen naast elkaar: veeg naar links of rechts (of tik op een tab)
  const pager = el('wo-pager'), tabs = [...root.querySelectorAll('#wo-tabs [role=tab]')], panels = [...pager.children];
  let settle = 0;
  tabs.forEach((tab, i) => tab.addEventListener('click', () => pager.scrollTo({ left: i * pager.clientWidth, behavior: 'smooth' })));
  pager.addEventListener('scroll', () => {
    const p = pager.scrollLeft / Math.max(1, pager.clientWidth);
    el('wo-tabs').style.setProperty('--p', p.toFixed(3));
    tabs.forEach((tab, i) => tab.setAttribute('aria-selected', String(Math.round(p) === i)));
    panels.forEach(panel => panel.classList.remove('weg'));
    clearTimeout(settle);
    // het paneel dat uit beeld is, neemt geen hoogte meer in
    settle = setTimeout(() => panels.forEach((panel, i) => panel.classList.toggle('weg', Math.round(p) !== i)), 150);
  }, { passive: true });
  panels.forEach((panel, i) => panel.classList.toggle('weg', i !== 0));
  let nextRoutine = '';  // naam van de routine die net is gestart
  let plan = [];        // gekozen oefeningen voor de start
  let state = null;     // lopende workout
  let ticker = 0;

  setInterval(() => root.querySelectorAll('.foto img + img').forEach(img => img.classList.toggle('aan')), 1200);
  const moving = (box, fotos) => {
    const key = fotos.join(' ');
    if (box.dataset.fotos === key) return;
    box.dataset.fotos = key;
    box.replaceChildren(...fotos.map(src => make('img', { src, alt: '' })));
  };

  // ---------- samenstellen ----------
  const numberField = (item, key, label, min, max, after) => {
    const input = make('input', { type: 'number', min, max, step: key === 'kg' ? 'any' : 1, value: item[key] ?? '', placeholder: key === 'kg' ? '0' : '' });
    input.inputMode = key === 'kg' ? 'decimal' : 'numeric';
    input.addEventListener('input', () => { item[key] = input.value === '' ? null : +input.value; after(); });
    return make('label', {}, make('small', { textContent: label }), input);
  };
  const unit = i => i.modus === 'tijd' ? 'sec' : 'reps';
  const summary = i => i.perSet
    ? `${i.perSet.length} sets · ${i.perSet.map(s => s.doel || 0).join(' / ')} ${unit(i)}${i.perSet.some(s => s.kg) ? ` · ${i.perSet.map(s => s.kg || 0).join(' / ')} kg` : ''}`
    : `${i.sets || 1} × ${i.doel || 0} ${unit(i)}${i.kg ? ` · ${i.kg} kg` : ''}`;
  const copy = o => ({ ...o, perSet: o.perSet?.map(s => ({ ...s })) });
  const baseFor = ex => ex.stretch ? { modus: 'tijd', sets: 2, doel: 30, rust: 10 }
    : { modus: ex.modus || 'reps', sets: ex.sets || 3, doel: ex.doel || 8, rust: ex.rust ?? 90 };
  // per set een eigen tijd/reps, gewicht en rust: perSet heeft dan één rij per set
  const fitSets = item => {
    if (!item.perSet) return;
    const n = Math.min(20, Math.max(1, Math.round(item.sets || 1)));
    item.perSet = Array.from({ length: n }, (_, i) => item.perSet[i] || { ...item.perSet[item.perSet.length - 1] });
  };
  const editor = (item, update) => {
    const box = make('div', { className: 'editor' });
    const build = () => {
      const mode = make('select', {}, new Option('Reps', 'reps'), new Option('Tijd', 'tijd'));
      mode.value = item.modus;
      mode.addEventListener('change', () => {
        item.modus = mode.value;
        item.doel = mode.value === 'tijd' ? 10 : 8;
        item.perSet?.forEach(s => { s.doel = item.doel; });
        update();
        build();
      });
      const sets = numberField(item, 'sets', 'sets', 1, 20, () => { fitSets(item); update(); });
      sets.querySelector('input').addEventListener('change', () => { if (item.perSet) build(); });
      const each = make('input', { type: 'checkbox', checked: !!item.perSet });
      each.addEventListener('change', () => {
        if (each.checked) item.perSet = Array.from({ length: Math.max(1, item.sets || 1) }, () => ({ doel: item.doel, kg: item.kg ?? null, rust: item.rust }));
        else delete item.perSet;
        fitSets(item);
        update();
        build();
      });
      const grid = make('div', { className: 'plan-fields' + (item.perSet ? ' kort' : '') },
        make('label', {}, make('small', { textContent: 'soort' }), mode), sets);
      if (!item.perSet) {
        grid.append(numberField(item, 'doel', item.modus === 'tijd' ? 'sec' : 'reps', 1, item.modus === 'tijd' ? 7200 : 1000, update),
          numberField(item, 'kg', 'kg', -200, 500, update), numberField(item, 'rust', 'rust s', 0, 900, update));
      }
      box.replaceChildren(grid, make('label', { className: 'each' }, each, make('span', { textContent: 'Elke set apart instellen' })),
        ...(item.perSet || []).map((s, i) => make('div', { className: 'set-row' }, make('b', { textContent: `Set ${i + 1}` }),
          numberField(s, 'doel', item.modus === 'tijd' ? 'sec' : 'reps', 1, item.modus === 'tijd' ? 7200 : 1000, update),
          numberField(s, 'kg', 'kg', -200, 500, update), numberField(s, 'rust', 'rust s', 0, 900, update))));
    };
    build();
    return box;
  };
  const picture = fotos => fotos?.length
    ? make('img', { className: 'thumb', src: fotos[0], alt: '', loading: 'lazy' })
    : make('span', { className: 'thumb' });
  let openItem = null;  // welke oefening staat uitgeklapt
  let ownKind = false;
  el('wo-soort').addEventListener('change', () => { ownKind = true; });
  const drawPlan = () => {
    el('wo-list').replaceChildren(...plan.map(item => {
      const text = make('small', { textContent: summary(item) });
      const head = make('button', { type: 'button', className: 'plan-head' },
        picture(item.fotos), make('span', {}, make('b', { textContent: item.naam }), text));
      head.setAttribute('aria-expanded', String(openItem === item));
      head.addEventListener('click', () => { openItem = openItem === item ? null : item; drawPlan(); });
      const card = make('div', { className: 'plan' }, head);
      if (openItem !== item) return card;
      const update = () => { text.textContent = summary(item); };
      const remove = make('button', { type: 'button', className: 'link error', textContent: 'Verwijderen' });
      remove.addEventListener('click', () => { plan.splice(plan.indexOf(item), 1); drawPlan(); });
      card.append(editor(item, update), remove);
      return card;
    }));
    el('wo-start').hidden = el('wo-soort-row').hidden = !plan.length;
    el('wo-browse-done').textContent = plan.length ? `Klaar (${plan.length})` : 'Klaar';
    // alleen stretches gekozen: dan is het een mobiliteitssessie (tenzij je zelf een soort koos)
    if (!ownKind) el('wo-soort').value = plan.length && plan.every(i => i.stretch) ? 'Mobiliteit' : 'Kracht';
  };
  const planned = naam => plan.findIndex(p => p.naam === naam);
  const toggle = ex => {
    const at = planned(ex.naam);
    if (at >= 0) plan.splice(at, 1);
    else plan.push({ naam: ex.naam, fotos: ex.fotos || [], stretch: !!ex.stretch, kg: null, ...baseFor(ex), ...(ex.eigen ? copy(ex.eigen) : {}) });
    drawPlan();
    return at < 0;
  };

  // ---------- oefeningen bladeren ----------
  let muscle = '', query = '', page = 0, more = true, loading = false, round = 0, chipsDrawn = false;
  const mark = (button, on) => {
    button.textContent = on ? '✓' : '+';
    button.classList.toggle('on', on);
    button.setAttribute('aria-pressed', String(on));
  };
  const editForm = ex => {
    const draft = { kg: null, ...baseFor(ex), ...copy(ex.eigen || {}) };
    const nameBox = make('label', { className: 'naam' }, make('small', { textContent: 'naam' }));
    const name = make('input', { type: 'text', value: ex.naam, maxLength: 80 });
    nameBox.append(name);
    const message = make('p', { className: 'muted center' });
    message.setAttribute('role', 'status');
    const button = make('button', { type: 'button', className: 'wide', textContent: 'Opslaan' });
    button.addEventListener('click', async () => {
      const body = new FormData();
      Object.entries({ csrf: el('csrf').value, oud: ex.naam, naam: name.value.trim(), modus: draft.modus,
        sets: draft.sets ?? '', doel: draft.doel ?? '', kg: draft.kg ?? '', rust: draft.rust ?? '',
        perset: draft.perSet ? JSON.stringify(draft.perSet) : '' }).forEach(([k, v]) => body.set(k, v));
      button.disabled = true;
      try {
        const res = await fetch('/workouts/aanpassen', { method: 'POST', body });
        const d = await res.json();
        if (!res.ok) throw new Error(d.fout);
        const at = planned(ex.naam);  // staat hij al in de workout, dan daar ook bijwerken
        if (at >= 0) { delete plan[at].perSet; Object.assign(plan[at], copy(d.eigen), { naam: d.naam }); }
        await loadSaved();
        drawPlan();
      } catch (error) {
        message.textContent = error.message || 'Opslaan lukte niet.';
        button.disabled = false;
      }
    });
    return make('div', { className: 'edit' }, nameBox, editor(draft, () => {}), button, message);
  };
  const showDetail = (card, ex) => {
    const open = card.querySelector('.detail');
    const info = card.querySelector('.ex-info');
    if (open) {
      open.remove();
      info?.setAttribute('aria-expanded', 'false');
      return;
    }
    const box = make('div', { className: 'detail' });
    if (card.parentElement === el('wo-saved-list')) box.append(editForm(ex));
    if (ex.fotos?.length) {
      const photos = make('div', { className: 'foto' });
      moving(photos, ex.fotos);
      box.append(photos);
    }
    if (card.parentElement !== el('wo-saved-list')) {
      if (ex.uitleg?.length) box.append(make('ol', {}, ...ex.uitleg.map(t => make('li', { textContent: t }))));
      box.append(make('a', { className: 'youtube', target: '_blank', rel: 'noopener', textContent: 'Zoek een video op YouTube ›',
        href: 'https://www.youtube.com/results?search_query=' + encodeURIComponent(ex.basis || ex.naam) }));
    }
    card.append(box);
    info?.setAttribute('aria-expanded', 'true');
  };
  const bookmark = async (naam, on) => {
    const body = new FormData();
    body.set('csrf', el('csrf').value);
    body.set('naam', naam);
    body.set('aan', on ? '1' : '0');
    const res = await fetch('/workouts/bewaar', { method: 'POST', body });
    if (!res.ok || res.redirected) throw new Error('Bewaren lukte niet.');
  };
  // bewaar-icoon: pijl in een bakje
  const SAVE_ICON = '<svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5v11m0 0L7.5 10M12 14.5l4.5-4.5M4 15v1.5A3.5 3.5 0 0 0 7.5 20h9a3.5 3.5 0 0 0 3.5-3.5V15"/></svg>';
  const star = (button, on) => {
    button.innerHTML = SAVE_ICON;
    button.classList.toggle('on', on);
    button.setAttribute('aria-pressed', String(on));
  };
  // sluit open hamburgermenu's bij een tik ergens anders
  const closeMenus = keep => root.querySelectorAll('.ex-menu').forEach(m => {
    if (m.parentElement === keep) return;
    m.parentElement.classList.remove('menu-open');
    m.remove();
  });
  document.addEventListener('click', e => closeMenus(e.target.closest('.ex')));
  const savedItem = ex => ({ naam: ex.naam, fotos: ex.fotos || [], stretch: !!ex.stretch, kg: null, ...baseFor(ex), ...(ex.eigen ? copy(ex.eigen) : {}) });
  // tik op een oefening of routine: nu doen of meteen loggen
  const choose = (title, logLabel, doNow, log) => {
    const close = () => layer.remove();
    const button = (text, className, action) => {
      const b = make('button', { type: 'button', className, textContent: text });
      b.addEventListener('click', () => { close(); action?.(); });
      return b;
    };
    const layer = make('div', { className: 'kies-laag' },
      make('div', { className: 'kies', role: 'dialog', ariaLabel: title },
        make('b', { textContent: title }),
        button('Nu doen', 'kies-knop', doNow), button(logLabel, 'kies-knop licht', log), button('Annuleren', 'tekstknop')));
    layer.addEventListener('click', e => { if (e.target === layer) close(); });
    document.body.append(layer);
  };
  // een workout of routine loggen zonder hem te doen: alle sets zoals gepland, bij de dag (of in de lopende sessie)
  const logItems = async (items, routine) => {
    const done = [];
    items.filter(i => !i.pauze).forEach(it => {
      const sets = Math.min(20, Math.max(1, Math.round(it.sets || 1)));
      for (let n = 0; n < sets; n++) {
        const doel = Math.max(1, Math.round(it.perSet?.[n]?.doel ?? it.doel ?? 1)), kg = it.perSet?.[n]?.kg ?? it.kg ?? null;
        done.push({ naam: it.naam, [it.modus === 'tijd' ? 'sec' : 'reps']: doel, kg });
      }
    });
    const body = new FormData();
    const stamp = Math.floor(Date.now() / 1000);
    body.set('csrf', el('csrf').value);
    body.set('live_id', Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, '0')).join(''));
    body.set('soort', items.every(i => i.stretch) ? 'Mobiliteit' : 'Kracht');
    body.set('start', stamp);
    body.set('eind', stamp);
    body.set('sets', JSON.stringify(done));
    body.set('routine', routine || '');
    try { const run = JSON.parse(localStorage.getItem(sessionKey)); if (run?.id > 0) body.set('concept', run.id); } catch {}
    try {
      const res = await fetch('/workouts/opslaan', { method: 'POST', body });
      if (res.redirected || !res.ok) throw new Error();
      const saved = await res.json();
      location.href = '/?maand=' + (saved.datum || new Date().toISOString()).slice(0, 7);
    } catch { alert('Loggen lukte niet. Controleer je verbinding en probeer het opnieuw.'); }
  };
  const startSaved = ex => {
    plan = [savedItem(ex)];
    ownKind = false;
    openItem = null;
    drawPlan();
    el('wo-start').click();
  };
  // routines: start een eerder gedownloade routine
  const routineItems = r => {
    const items = [];
    r.oefeningen.forEach(e => {
      // een pauze hoort bij de oefening ervoor: zij vervangt de rust na de laatste set
      if (e.pauze) { if (items.length) items[items.length - 1].pauzeNa = e.doel; return; }
      items.push({ naam: e.naam, fotos: e.fotos || [], stretch: false, modus: e.modus, sets: e.sets, doel: e.doel, rust: e.rust, kg: e.kg ?? null });
    });
    return items;
  };
  const startRoutine = r => {
    nextRoutine = r.naam || '';
    plan = routineItems(r);
    ownKind = false;
    openItem = null;
    drawPlan();
    el('wo-start').click();
  };
  if (window.KDRoutines && el('wo-routines-mijn') && el('wo-routines')) {
    let catalog;
    const mine = window.KDRoutines.mount(el('wo-routines-mijn'), {
      url: '/routines/mijn', onStart: r => choose(r.naam, 'Routine loggen', () => startRoutine(r), () => logItems(routineItems(r), r.naam)), emptyText: 'Je hebt nog geen routines gedownload.',
      onChange: () => catalog.reload()  // verwijderd? dan kan hij in de catalogus opnieuw gedownload worden
    });
    catalog = window.KDRoutines.mount(el('wo-routines'), {
      url: '/routines/catalogus', downloadable: true, onDownloaded: () => mine.reload()
    });
  }
  const savedCard = ex => {
    const info = make('button', { type: 'button', className: 'ex-info' },
      picture(ex.fotos), make('span', {}, make('b', { textContent: ex.naam }),
        make('small', { textContent: summary(ex.eigen || { kg: null, ...baseFor(ex) }) })));
    info.setAttribute('aria-label', ex.naam + ' starten');
    const burger = make('button', { type: 'button', className: 'ex-burger' });
    burger.setAttribute('aria-label', 'Menu voor ' + ex.naam);
    burger.setAttribute('aria-haspopup', 'true');
    burger.innerHTML = '<svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M4 12h16M4 17h16"/></svg>';
    const card = make('div', { className: 'ex' }, make('div', { className: 'ex-row' }, info, burger));
    card.dataset.naam = ex.naam;
    info.addEventListener('click', () => choose(ex.naam, 'Workout loggen', () => startSaved(ex), () => logItems([savedItem(ex)], '')));
    burger.addEventListener('click', e => {
      e.stopPropagation();
      const open = card.querySelector('.ex-menu');
      closeMenus();
      if (open) return;
      const edit = make('button', { type: 'button', textContent: 'Aanpassen' });
      const remove = make('button', { type: 'button', className: 'error', textContent: 'Verwijderen uit mijn oefeningen' });
      const menu = make('div', { className: 'ex-menu', role: 'menu' }, edit, remove);
      edit.addEventListener('click', () => { closeMenus(); showDetail(card, ex); });
      remove.addEventListener('click', async () => {
        closeMenus();
        if (ex.eigen && !confirm('Verwijderen uit Mijn oefeningen? Je aanpassingen gaan verloren.')) return;
        try {
          await bookmark(ex.naam, false);
          loadSaved();
        } catch (error) {
          el('wo-saved-status').textContent = error.message;
        }
      });
      card.classList.add('menu-open');  // het menu komt boven de kaarten eronder
      card.append(menu);
    });
    return card;
  };
  const resultCard = (ex, saved = false) => {
    if (saved) return savedCard(ex);
    const info = make('button', { type: 'button', className: 'ex-info' },
      make('span', {}, make('b', { textContent: ex.naam })));
    info.setAttribute('aria-label', 'Bekijk informatie over ' + ex.naam);
    info.setAttribute('aria-expanded', 'false');
    const keepIt = make('button', { type: 'button', className: 'ex-star' });
    keepIt.setAttribute('aria-label', ex.naam + ' bewaren');
    star(keepIt, ex.bewaard);
    const card = make('div', { className: 'ex' }, make('div', { className: 'ex-row' }, info, keepIt));
    keepIt.addEventListener('click', async () => {
      if (ex.bewaard && ex.eigen && !confirm('Verwijderen uit Mijn oefeningen? Je aanpassingen gaan verloren.')) return;
      try {
        await bookmark(ex.naam, !ex.bewaard);
        ex.bewaard = !ex.bewaard;
        star(keepIt, ex.bewaard);
        if (card.parentElement === el('wo-saved-list')) loadSaved();
      } catch (error) {
        el(card.parentElement === el('wo-saved-list') ? 'wo-saved-status' : 'wo-status').textContent = error.message;
      }
    });
    info.addEventListener('click', () => showDetail(card, ex));
    card.dataset.naam = ex.naam;
    return card;
  };
  // bewaarde oefeningen staan direct op de workoutspagina
  let savedRound = 0;
  const loadSaved = async () => {
    const mine = ++savedRound;
    try {
      const items = [];
      for (let p = 1, again = true; again; p++) {
        const res = await fetch('/workouts/oefeningen?' + new URLSearchParams({ spier: 'bewaard', pagina: p }));
        if (res.redirected) return location.reload();
        if (!res.ok) throw new Error();
        const d = await res.json();
        items.push(...d.items);
        again = d.meer;
      }
      if (mine !== savedRound) return;
      el('wo-saved-list').replaceChildren(...items.map(savedCard));
      el('wo-saved-status').textContent = items.length ? '' : 'Nog geen oefeningen. Voeg oefeningen toe en tik op het bewaar-icoon.';
    } catch {
      if (mine === savedRound) el('wo-saved-status').textContent = 'Je oefeningen laden lukte niet.';
    }
  };
  const fetchPage = async () => {
    if (loading || !more || el('wo-browse').hidden) return;
    loading = true;
    const mine = round;
    el('wo-status').textContent = 'Laden…';
    try {
      const res = await fetch('/workouts/oefeningen?' + new URLSearchParams({ spier: muscle, q: query, pagina: page + 1 }));
      if (res.redirected) return location.reload();
      const d = await res.json();
      if (!res.ok) throw new Error(d.fout);
      if (mine !== round) return;
      if (d.melding) throw new Error(d.melding);
      page++;
      more = d.meer;
      if (!chipsDrawn && d.spieren) {  // categorie-tabs zodra de beheerder er heeft toegevoegd
        chipsDrawn = true;
        el('wo-muscles').hidden = !d.spieren.length;
        el('wo-kop').hidden = d.spieren.length > 0;
        el('wo-muscles').replaceChildren(...d.spieren.map(([id, name]) => {
          const chip = make('button', { type: 'button', textContent: name, className: id === muscle ? 'on' : '' });
          chip.addEventListener('click', () => {
            muscle = id;
            el('wo-muscles').querySelectorAll('button').forEach(b => b.classList.toggle('on', b === chip));
            restart();
          });
          return chip;
        }));
      }
      el('wo-results').append(...d.items.map(ex => resultCard(ex)));
      el('wo-status').textContent = el('wo-results').childElementCount ? ''
        : 'Niets gevonden.';
    } catch (error) {
      if (mine !== round) return;
      more = false;
      el('wo-status').textContent = error.message || 'Laden lukte niet.';
    } finally {
      loading = false;
      if (mine !== round) fetchPage();
      else if (more && el('wo-more').getBoundingClientRect().top < innerHeight + 200) setTimeout(fetchPage, 0);
    }
  };
  const restart = () => {
    round++;
    page = 0;
    more = true;
    el('wo-results').replaceChildren();
    fetchPage();
  };
  let typing = 0;
  el('wo-search').addEventListener('input', e => {
    clearTimeout(typing);
    const value = e.target.value.trim();
    el('wo-own').hidden = !value;
    el('wo-own').textContent = `+ Eigen oefening “${value}”`;
    typing = setTimeout(() => { query = value; restart(); }, 350);
  });
  el('wo-own').addEventListener('click', () => {
    const name = el('wo-search').value.trim().slice(0, 80);
    if (!name) return;
    bookmark(name, true).then(() => {  // eigen oefeningen komen ook bij Bewaard
      el('wo-own').textContent = `✓ ${name} bewaard`;
    }).catch(() => { el('wo-own').textContent = 'Bewaren lukte niet.'; });
  });
  new IntersectionObserver(entries => { if (entries[0].isIntersecting) fetchPage(); }, { rootMargin: '300px' }).observe(el('wo-more'));
  el('wo-browse-open').addEventListener('click', () => {
    view('browse');
    restart();
  });
  el('wo-browse-done').addEventListener('click', () => { openItem = null; drawPlan(); view('pick'); loadSaved(); });
  el('wo-routine-open').addEventListener('click', () => view('routine-browse'));
  el('wo-routine-done').addEventListener('click', () => { drawPlan(); view('pick'); });

  // ---------- geluid en scherm aan ----------
  let audio = null, lock = null;
  const unlockAudio = () => {
    if (document.documentElement.classList.contains('native')) return;  // in de app geen geluid
    try { audio = audio || new (window.AudioContext || window.webkitAudioContext)(); audio.resume(); } catch {}
  };
  const tone = (freq, length) => {
    navigator.vibrate?.(length * 1000);
    if (!audio) return;
    audio.resume?.();
    const osc = audio.createOscillator(), gain = audio.createGain();
    osc.frequency.value = freq;
    gain.gain.value = 0.3;
    osc.connect(gain).connect(audio.destination);
    osc.start();
    osc.stop(audio.currentTime + length);
  };
  // een tik op 3, 2 en 1 seconde, en een hogere lange toon op nul
  let ticked = 0;
  const countBeep = left => {
    const second = Math.ceil(left);
    if (second >= 1 && second <= 3 && second !== ticked) tone(700, 0.15);
    ticked = second;
  };
  const goBeep = () => { ticked = 0; tone(1100, 0.6); };
  const awake = async () => { try { lock = await navigator.wakeLock?.request('screen'); } catch {} };
  document.addEventListener('visibilitychange', () => { if (!document.hidden && state && !el('wo-live').hidden) awake(); });

  // ---------- opslaan bij de dag ----------
  let saving = false, again = false, result = null, failed = '';
  // overgeslagen sets (met vooruit) staan wel in state.done, maar tellen niet als gedaan
  const performed = () => state.done.filter(d => !d.skip);
  const payload = () => JSON.stringify(performed().map(d => ({ naam: d.naam, reps: d.reps ?? null, sec: d.sec ?? null, kg: d.kg })));
  const status = text => { el('wo-saved').textContent = text; };
  const save = async () => {
    if (saving) { again = true; return; }
    saving = true;
    do {
      again = false;
      failed = '';
      const body = new FormData();
      body.set('csrf', el('csrf').value);
      body.set('live_id', state.id);
      body.set('soort', state.soort);
      body.set('start', Math.floor(state.start / 1000));
      body.set('eind', Math.floor((state.last || state.start) / 1000));
      body.set('sets', payload());
      body.set('routine', state.routine || '');
      // loopt de sessietimer en is zijn training aangemaakt, dan gaan de sets daarin
      try { const run = JSON.parse(localStorage.getItem(sessionKey)); if (run?.id > 0) body.set('concept', run.id); } catch {}
      status('Opslaan…');
      try {
        const res = await fetch('/workouts/opslaan', { method: 'POST', body });
        if (res.redirected) throw new Error('Je sessie is verlopen. Log opnieuw in.');
        if (!res.ok) throw new Error('Opslaan lukte niet (fout ' + res.status + ').');
        result = await res.json();
        status(performed().length ? 'Opgeslagen ✓' : '');
      } catch (error) {
        failed = error instanceof TypeError ? 'Geen verbinding.' : error.message;
        status('Niet opgeslagen');
      }
    } while (again);
    saving = false;
    if (!el('wo-end').hidden) drawEnd();
  };
  addEventListener('online', () => { if (state && failed) save(); });

  // ---------- live ----------
  const view = name => {
    ['pick', 'browse', 'routine-browse', 'live', 'end'].forEach(v => { el('wo-' + v).hidden = v !== name; });
    el('wo-top').hidden = name === 'live' || name === 'browse' || name === 'routine-browse' || name === 'end';
    scrollTo(0, 0);
  };
  const item = () => state.items[state.pos];
  const doneFor = i => state.done.filter(d => d.i === i).length;
  const curSet = () => Math.min(doneFor(state.pos), item().sets - 1);
  const val = (it, key, n = curSet()) => it.perSet?.[n]?.[key] ?? it[key];
  // laadbalk: in de actieve fase groeit hij naar rechts, in de rust loopt hij rood terug naar links
  const balk = (part, soort = '') => {
    const p = Math.max(0, Math.min(1, part));
    el('wo-balk').className = 'balk ' + soort;
    el('wo-balk-vul').style.width = (100 * p).toFixed(1) + '%';
    el('wo-balk').setAttribute('aria-valuenow', String(Math.round(100 * p)));
  };
  // de komende sets na de set die nu in beeld is, in de volgorde waarin je ze doet
  const upcoming = (count = 2) => {
    const counts = state.items.map((_, i) => doneFor(i));
    let p = state.pos;
    const out = [];
    for (let k = 0; k < count; k++) {
      if (counts[p] < state.items[p].sets) counts[p]++;  // de huidige set is dan klaar
      if (counts[p] >= state.items[p].sets) {
        const next = Array.from({ length: state.items.length }, (_, s) => (p + s + 1) % state.items.length)
          .find(i => counts[i] < state.items[i].sets);
        if (next === undefined) break;
        p = next;
      }
      const it = state.items[p], at = counts[p];
      const bits = [`${val(it, 'doel', at)} ${it.modus === 'tijd' ? 'sec' : 'reps'}`];
      if (val(it, 'kg', at)) bits.push(`${val(it, 'kg', at)} kg`);
      // dezelfde oefening: alleen het setnummer; een andere oefening: met naam
      const titel = p === state.pos ? `Set ${at + 1} van ${it.sets}` : `${it.naam} · set ${at + 1} van ${it.sets}`;
      out.push(make('div', { className: 'straks-rij' }, make('b', { textContent: titel }), make('span', { textContent: bits.join(' · ') })));
    }
    return out;
  };
  // volgende oefening na de huidige die nog niet vol is
  const nextOpen = () => {
    for (let step = 1; step <= state.items.length; step++) {
      const i = (state.pos + step) % state.items.length;
      if (doneFor(i) < state.items[i].sets) return i;
    }
    return -1;
  };
  const time = () => state.paused || now();
  // alle sets gedaan: geen reps of kg meer kiezen, maar naar het eindscherm met de log-knop
  const allDone = () => state.items.every((it, i) => doneFor(i) >= it.sets);
  const draw = () => {
    if (allDone()) return end();
    const it = item(), timed = it.modus === 'tijd', resting = !!state.rest;
    // tijdens de rust blijft de set die je net deed in beeld; pas als de nieuwe set begint gaat alles door
    const last = state.done[state.done.length - 1];
    const shown = resting && last ? last.i : state.pos;
    const sit = state.items[shown], n = doneFor(shown), at = resting && last ? n - 1 : n;
    el('wo-name').textContent = sit.naam;
    el('wo-set').textContent = state.items.length > 1 ? `Set ${shown + 1}/${state.items.length}`
      : n >= sit.sets && !resting ? `${n} van ${sit.sets} sets gedaan` : `Set ${at + 1} van ${sit.sets}`;
    if (sit.modus === 'tijd' && val(sit, 'kg', Math.min(at, sit.sets - 1))) el('wo-set').textContent += ` · ${val(sit, 'kg', Math.min(at, sit.sets - 1))} kg`;
    el('wo-doel-label').textContent = timed ? 'seconden' : 'reps';
    el('wo-in-doel').value = val(it, 'doel') ?? '';
    el('wo-in-kg').value = val(it, 'kg') ?? '';
    // bij een timer (tijd of rust) alleen de timer met terug, pauze/start en vooruit
    const clockView = resting || timed;
    el('wo-timer').hidden = !clockView;
    el('wo-bar').classList.toggle('alleen-annuleren', !clockView);  // bij reps: alleen annuleren, geen timerknoppen
    el('wo-stop').hidden = clockView && !state.paused;  // bij een timer kan annuleren pas in pauze
    el('wo-next').replaceChildren(...upcoming());
    el('wo-back').disabled = !state.done.length;
    el('wo-pic').hidden = !sit.fotos?.length;
    moving(el('wo-pic'), sit.fotos || []);
    el('wo-steppers').hidden = clockView;
    el('wo-done').hidden = clockView;
    // bolletjes: gedane sets zijn gevuld, de set waar je nu bent is iets lichter dan de rest
    // tijdens de rust blijft het bolletje van de set die je net deed lichter
    const current = resting && last ? n - 1 : n < sit.sets ? n : -1;
    el('wo-dots').replaceChildren(...Array.from({ length: Math.max(sit.sets, n) }, (_, i) =>
      make('i', { className: i < n ? 'on' : i === current ? 'on nu' : '' })));
    el('wo-live').classList.toggle('paused', !!state.paused);
    tick();
  };
  // alleen voor de allereerste set 5 seconden klaar maken; beeped: de starttoon klonk al
  const startTimer = (beeped = false) => {
    state.timer = { go: now() + (performed().length ? 0 : 5000), doel: Math.round(val(item(), 'doel')), started: beeped };
  };
  // midden in de timer: pauze tijdens rust of een set, anders start
  const playIcon = () => {
    const playing = !state.paused && !!(state.rest || state.timer);
    el('wo-play').dataset.icon = playing ? 'pause' : 'play';
    el('wo-play').setAttribute('aria-label', playing ? 'Pauze' : state.paused ? 'Verder' : 'Start');
  };
  const finishSet = value => {
    const it = item(), at = curSet(), kg = val(it, 'kg', at);
    let rust = val(it, 'rust', at);
    if (it.pauzeNa && doneFor(state.pos) + 1 >= it.sets) rust = it.pauzeNa;  // pauze na de laatste set van deze oefening
    state.done.push({ i: state.pos, naam: it.naam, [it.modus === 'tijd' ? 'sec' : 'reps']: value, kg });
    state.last = now();
    state.timer = null;
    if (doneFor(state.pos) >= it.sets) {
      const next = nextOpen();
      if (next === -1) { keep(); return end(); }
      state.pos = next;
    }
    state.rest = rust > 0 ? { until: now() + rust * 1000, total: rust } : null;
    keep();
    draw();
    save();
  };
  const tick = () => {
    if (!state || el('wo-live').hidden) return;
    playIcon();
    if (state.rest) {
      const left = (state.rest.until - time()) / 1000;
      if (left <= 0) {
        state.rest = null;
        // getimede set start vanzelf; niet als de app op de achtergrond staat of de rust al lang voorbij is
        goBeep();
        if (item().modus === 'tijd' && val(item(), 'doel') >= 1 && left > -3 && !document.hidden) startTimer(true);
        keep();
        return draw();
      }
      countBeep(left);
      el('wo-time').textContent = clock(Math.ceil(left));
      el('wo-phase').textContent = state.paused ? 'gepauzeerd' : 'rust';
      return balk(left / state.rest.total, 'rust');
    }
    const it = item(), t = state.timer;
    el('wo-done').disabled = !!state.paused;
    if (it.modus !== 'tijd') { el('wo-done').textContent = 'Set klaar'; return; }
    if (!t) {
      el('wo-time').textContent = val(it, 'doel') || 0;
      el('wo-phase').textContent = state.paused ? 'gepauzeerd' : 'seconden';
      return balk(0);
    }
    const ready = (t.go - time()) / 1000;
    if (ready > 0) {
      countBeep(ready);
      el('wo-time').textContent = Math.ceil(ready);
      el('wo-phase').textContent = state.paused ? 'gepauzeerd' : 'klaar maken';
      return balk(1 - ready / 5, 'klaar');
    }
    if (!t.started) { t.started = true; goBeep(); }
    const left = t.doel + ready;
    if (left <= 0) { goBeep(); return finishSet(t.doel); }
    countBeep(left);
    el('wo-time').textContent = Math.ceil(left);
    el('wo-phase').textContent = state.paused ? 'gepauzeerd' : 'vasthouden';
    balk(1 - left / t.doel);
  };
  const run = () => {
    view('live');
    awake();
    clearInterval(ticker);
    ticker = setInterval(tick, 100);
    draw();
  };
  const resume = () => {
    if (!state.paused) return;
    const gap = now() - state.paused;
    state.pausedFor = (state.pausedFor || 0) + gap;
    if (state.rest) state.rest.until += gap;
    if (state.timer) state.timer.go += gap;
    state.paused = 0;
  };

  el('wo-start').addEventListener('click', () => {
    const items = plan.map(i => {
      const c = { ...i, sets: Math.min(20, Math.max(1, Math.round(i.sets || 1))),
        doel: Math.max(1, Math.round(i.doel || 1)), rust: Math.min(900, Math.max(0, Math.round(i.rust || 0))) };
      if (i.perSet) {
        c.perSet = i.perSet.map(s => ({ doel: Math.max(1, Math.round(s.doel || c.doel)), kg: s.kg ?? null,
          rust: Math.min(900, Math.max(0, Math.round(s.rust ?? c.rust))) }));
        fitSets(c);
      }
      return c;
    });
    const id = Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, '0')).join('');
    state = { id, soort: el('wo-soort').value, start: now(), last: 0, items, pos: 0, done: [], rest: null, timer: null, routine: nextRoutine };
    nextRoutine = '';
    result = null;
    unlockAudio();
    keep();
    run();
  });
  el('wo-done').addEventListener('click', () => {
    unlockAudio();
    const it = item();
    if (!(val(it, 'doel') >= 1)) return el('wo-in-doel').focus();
    finishSet(Math.round(val(it, 'doel')));
  });
  const setValue = (key, value) => {
    if (value !== null) {
      value = key === 'kg' ? Math.min(500, Math.max(-200, value)) : Math.min(item().modus === 'tijd' ? 7200 : 1000, Math.max(1, Math.round(value)));
    }
    (item().perSet ? item().perSet[curSet()] : item())[key] = value;
    keep();
  };
  root.querySelectorAll('[data-step]').forEach(b => b.addEventListener('click', () => {
    if (state.timer) return;
    const key = b.dataset.step;
    setValue(key, (val(item(), key) || 0) + +b.dataset.by);
    draw();
  }));
  ['doel', 'kg'].forEach(key => el('wo-in-' + key).addEventListener('change', e => {
    setValue(key, e.target.value === '' ? null : +e.target.value);
    draw();
  }));
  const togglePause = () => {
    unlockAudio();
    if (state.paused) resume(); else state.paused = now();
    keep();
    draw();
  };
  el('wo-play').addEventListener('click', () => {
    // Bij reps is er geen afteltimer, maar pauzeren moet de hele workout wel stilzetten.
    if (state.paused || state.rest || state.timer || item().modus !== 'tijd') return togglePause();
    unlockAudio();
    startTimer();
    keep();
    draw();
  });
  // één set van de huidige oefening overslaan, niet de hele oefening, zonder rust ertussen
  const skipSet = () => {
    const left = state.items.reduce((sum, it, i) => sum + Math.max(0, it.sets - doneFor(i)), 0);
    if (left <= 1 && !confirm(state.routine ? 'Dit was de laatste set. Routine afronden?' : 'Dit was de laatste set. Workout afronden?')) return draw();
    const it = item();
    state.timer = null;
    state.done.push({ i: state.pos, naam: it.naam, skip: true });  // telt voor de bolletjes, wordt niet opgeslagen
    if (doneFor(state.pos) >= it.sets) {
      const next = nextOpen();
      if (next === -1) { keep(); return end(); }
      state.pos = next;
    }
    if (item().modus === 'tijd' && val(item(), 'doel') >= 1) startTimer();
    keep();
    draw();
  };
  // tijdens rust: rust overslaan; anders één set overslaan
  const forward = () => {
    unlockAudio();
    resume();
    // tijdens een set: tel wat je al vasthield en ga naar de rust
    const held = !state.rest && state.timer ? Math.floor((now() - state.timer.go) / 1000) : 0;
    if (held >= 1) return finishSet(Math.min(held, state.timer.doel));
    ticked = 0;
    if (state.rest) {
      state.rest = null;
      if (item().modus === 'tijd' && val(item(), 'doel') >= 1) startTimer();
      keep();
      return draw();
    }
    skipSet();
  };
  el('wo-fwd').addEventListener('click', forward);
  const back = () => {
    const last = state.done.pop();
    if (!last) return;
    resume();
    state.pos = last.i;
    state.rest = state.timer = null;
    keep();
    draw();
    save();
  };
  el('wo-back').addEventListener('click', back);
  el('wo-stop').addEventListener('click', () => {
    forget();
    clearInterval(ticker);
    lock?.release?.();
    plan = [];
    openItem = null;
    ownKind = false;
    drawPlan();
    reset();
  });

  // ---------- einde ----------
  const drawEnd = () => {
    const rows = state.items.map((it, i) => {
      const sets = state.done.filter(d => d.i === i && !d.skip);
      if (!sets.length) return null;
      // gelijke sets achter elkaar samenvoegen: "3 × 8 reps · 20 kg"
      const label = d => (d.sec ? d.sec + ' s' : d.reps + ' reps') + (d.kg ? ` · ${d.kg} kg` : '');
      const groups = [];
      sets.forEach(d => { const g = groups[groups.length - 1]; if (g && g.text === label(d)) g.n++; else groups.push({ text: label(d), n: 1 }); });
      const text = groups.map(g => `${g.n} × ${g.text}`).join(', ');
      return make('div', { className: 'sum' }, make('b', { textContent: it.naam }), make('small', { textContent: text }));
    }).filter(Boolean);
    el('wo-summary').replaceChildren(...rows);
    el('wo-summary').hidden = !rows.length;
    el('wo-end-title').textContent = rows.length ? (state.routine ? 'Routine afgerond!' : 'Klaar!') : 'Geen sets gedaan';
    const saved = !saving && !failed;
    el('wo-end-status').textContent = !rows.length ? 'Er is niets opgeslagen.'
      : saving ? 'Opslaan…' : failed ? failed + ' Je sets staan nog op dit apparaat.'
      : `${performed().length} sets in ${clock(((state.last || state.start) - state.start) / 1000)}, bij je dag gezet.`;
    el('wo-retry').hidden = !failed;
    // zonder parameters opent de agenda het logscherm, dus altijd een maand meegeven
    el('wo-view').textContent = state.routine ? 'Routine loggen' : 'Workout loggen';
    // de sets zijn al bij je dag gezet: de knop brengt je naar de agenda
    el('wo-view').href = '/?maand=' + (result?.datum || new Date().toISOString()).slice(0, 7);
    if (saved) forget();
  };
  const end = () => {
    clearInterval(ticker);
    state.rest = state.timer = null;
    lock?.release?.();
    keep();
    view('end');
    drawEnd();
    save();
  };
  el('wo-retry').addEventListener('click', () => { save(); drawEnd(); });
  const reset = () => {
    state = null;
    el('wo-resume').hidden = true;
    view('pick');
  };
  el('wo-view').addEventListener('click', e => {
    if (failed && !confirm('Deze workout is niet opgeslagen. Toch weggooien?')) e.preventDefault();
  });

  // ---------- verdergaan na afsluiten ----------
  try {
    const old = JSON.parse(localStorage.getItem(KEY));
    if (old?.items?.length && now() - (old.last || old.start) < 6 * 3600e3) {
      el('wo-resume').hidden = false;
      el('wo-go-on').addEventListener('click', () => { state = old; unlockAudio(); run(); });
      // wat al gedaan is blijft bij de dag staan; alleen de niet-opgeslagen rest wordt nog verstuurd
      el('wo-drop').addEventListener('click', async () => {
        state = old;
        await save();
        if (failed) return alert(failed + ' Probeer het later opnieuw.');
        forget();
        reset();
      });
    } else if (old) {
      state = old;
      save().then(() => { if (!failed) forget(); state = null; });
    }
  } catch {}
  drawPlan();
  loadSaved();
})();
