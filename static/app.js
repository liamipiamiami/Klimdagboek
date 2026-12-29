const $ = s => document.querySelector(s);

// niet zoomen en niet kopiëren (Safari negeert user-scalable=no); typen in velden blijft gewoon werken
['gesturestart', 'gesturechange', 'dblclick'].forEach(soort => document.addEventListener(soort, e => e.preventDefault(), { passive: false }));
document.addEventListener('touchmove', e => { if (e.touches.length > 1) e.preventDefault(); }, { passive: false });
addEventListener('wheel', e => { if (e.ctrlKey) e.preventDefault(); }, { passive: false });
['copy', 'cut', 'contextmenu'].forEach(soort => document.addEventListener(soort, e => {
  if (!e.target.closest?.('.text code')) e.preventDefault();  // het adres bij Google Health koppelen moet je kunnen overnemen
}));

// logknop breed bij omhoog scrollen, compact bij omlaag
const scrollStand = new WeakMap();
document.addEventListener('scroll', e => {
  const el = e.target === document ? document.scrollingElement : e.target;
  if (!el?.clientHeight) return;
  const y = Math.min(Math.max(el.scrollTop, 0), el.scrollHeight - el.clientHeight);  // iOS veert door
  const vorige = scrollStand.get(el);
  if (vorige !== undefined && Math.abs(y - vorige) < 8) return;
  scrollStand.set(el, y);
  if (vorige !== undefined) document.documentElement.classList.toggle('log-breed', y < vorige);
}, { capture: true, passive: true });
scrollStand.set(document.scrollingElement, 0);
const agenda = $('#agenda');

// profielmenu: tik ernaast of Escape sluit het
const menu = $('.pmenu');
if (menu) {
  addEventListener('click', e => { if (!menu.contains(e.target)) menu.open = false; });
  addEventListener('keydown', e => { if (e.key === 'Escape') menu.open = false; });
  addEventListener('pageshow', () => { menu.open = false; });
}

// bevestigen voor formulieren met data-confirm (inline scripts mogen niet door de CSP)
document.querySelectorAll('form[data-confirm]').forEach(f =>
  f.addEventListener('submit', e => { if (!confirm(f.dataset.confirm)) e.preventDefault(); }));

document.querySelectorAll('button[data-confirm]').forEach(b =>
  b.addEventListener('click', e => { if (!confirm(b.dataset.confirm)) e.preventDefault(); }));

// beheerder: een oefening kiezen vult naam, tekst en plaatje meteen in
if ($('#oef-form')) {
  let items = [];
  try { items = JSON.parse($('#oef-data').textContent); } catch {}
  const form = $('#oef-form');
  const show = () => {
    const item = items.find(i => i.waarde === $('#oef-kies').value);
    $('#oef-naam').value = item ? item.naam : '';
    $('#oef-tekst').value = item ? item.tekst : '';
    $('#oef-cat').value = item ? item.categorie : 'klimmen';
    $('#oef-foto').value = '';
    $('#oef-img').src = item && item.foto ? item.foto : '';
    $('#oef-plaatje').hidden = !(item && item.foto);
    $('#oef-foto-wis').hidden = !(item && item.foto);
    $('#oef-terug').hidden = !(item && item.groep === 'Fingers' && item.aangepast);
    $('#oef-weg').hidden = !(item && item.groep === 'Toegevoegd');
  };
  $('#oef-kies').addEventListener('change', show);
  show();
}

// fasepagina: de kleurstip volgt de keuze
document.querySelectorAll('.fase-rij select').forEach(sel => sel.addEventListener('change', () => {
  const row = sel.closest('.fase-rij');
  if (sel.value) row.dataset.fase = sel.value; else delete row.dataset.fase;
}));

// instellingen in tabbladen
const panes = document.querySelectorAll('[data-pane]');
if ($('#set-tabs')) {
  const tabs = $('#set-tabs').querySelectorAll('button[data-tab]');
  const open = name => {
    if (![...tabs].some(t => t.dataset.tab === name)) name = 'account';
    tabs.forEach(t => t.classList.toggle('on', t.dataset.tab === name));
    panes.forEach(p => { p.hidden = p.dataset.pane !== name; });
    try { sessionStorage.setItem('kd-tab', name); } catch {}
    // URL bijwerken zonder herladen (continuïteit)
    try {
      const u = new URL(location.href);
      if (name === 'account') u.searchParams.delete('tab'); else u.searchParams.set('tab', name);
      history.replaceState(null, '', u.pathname + u.search);
    } catch {}
  };
  tabs.forEach(t => t.addEventListener('click', () => open(t.dataset.tab)));
  let last = null;
  try { last = sessionStorage.getItem('kd-tab'); } catch {}
  open(new URLSearchParams(location.search).get('tab') || last || 'account');
}

if (agenda) {
  history.scrollRestoration = 'manual';
  const center = id => {
    const month = document.getElementById(id);
    if (!month) return false;
    const box = month.getBoundingClientRect();
    scrollTo(0, box.top + scrollY - Math.max(0, (innerHeight - box.height) / 2));
    return true;
  };
  // iOS kent de schermhoogte pas laat: blijven centreren tot je zelf het scherm aanraakt
  let touched = false;
  const settle = () => { if (!touched) center(document.body.dataset.focus); };
  ['touchstart', 'wheel', 'mousedown', 'keydown'].forEach(type =>
    addEventListener(type, () => { touched = true; }, { once: true, passive: true }));
  settle();
  requestAnimationFrame(settle);
  addEventListener('pageshow', settle);
  addEventListener('resize', settle);
  [100, 400, 900].forEach(ms => setTimeout(settle, ms));

  let busy = false;
  let ready = false; // pas bijladen als de maand in het midden staat
  const load = async older => {
    const edge = older ? agenda.firstElementChild : agenda.lastElementChild;
    const res = await fetch(`/maanden?${older ? 'voor' : 'na'}=${edge.dataset.month}`);
    if (res.redirected) return location.reload(); // sessie verlopen
    if (!res.ok) return;
    const html = await res.text();
    const before = document.documentElement.scrollHeight;
    const y = scrollY;
    agenda.insertAdjacentHTML(older ? 'afterbegin' : 'beforeend', html);
    // bij oudere maanden bovenaan de scrollpositie vasthouden
    if (older) scrollTo(0, y + document.documentElement.scrollHeight - before);
  };
  const todayButton = $('#to-today');
  const check = async () => {
    const month = document.querySelector('.day.today')?.closest('.month');
    const box = month?.getBoundingClientRect();
    todayButton.hidden = !!box && box.bottom > 0 && box.top < innerHeight;
    if (busy || !ready) return;
    const older = scrollY < 1500;
    const newer = document.documentElement.scrollHeight - scrollY - innerHeight < 1500;
    if (!older && !newer) return;
    busy = true;
    try { await load(older); } finally { busy = false; }
  };
  addEventListener('scroll', check, { passive: true });
  todayButton.addEventListener('click', () => {
    const today = $('.day.today');
    if (today) today.scrollIntoView({ block: 'center', behavior: 'auto' });
    else location.href = '/?maand=' + new Date().toISOString().slice(0, 7);
  });
  setTimeout(() => { ready = true; check(); }, 1000);

  // terug in de app: huidige maand in het midden, na een uur ook het logscherm
  let hidden = 0;
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) { hidden = Date.now(); return; }
    if (!hidden || $('#log')) return;
    if (Date.now() - hidden > 3600e3) return location.replace('/');
    const month = $('.day.today')?.closest('.month');
    if (month) center(month.id); else location.replace('/?maand=' + new Date().toISOString().slice(0, 7));
  });
}

const form = $('#log');
if (form) {
  const mins = v => v ? +v.slice(0, 2) * 60 + +v.slice(3, 5) : null;
  const span = (a, b) => {
    const x = mins(form[a].value), y = mins(form[b].value);
    return x === null || y === null ? null : (y - x + 1440) % 1440;
  };
  const update = () => {
    let used = 0;
    form.querySelectorAll('[name^=min_]').forEach(i => used += +i.value || 0);
    const total = span('start_tijd', 'eind_tijd');
    $('#training-calc').textContent = total ? `${used}/${total} minuten` : used ? `${used} minuten` : '';
    $('#training-calc').classList.toggle('error', !!total && used > total);
    form.querySelectorAll('.slider').forEach(s => {
      s.max = Math.max(total || 480, +s.value);   // limiet = minuten van de sessie
      s.style.setProperty('--fill', (100 * s.value / s.max) + '%');
      s.parentElement.querySelector('.min-out').textContent = +s.value ? `${s.value} min` : '–';
    });
    const sleep = span('slaap_van', 'slaap_tot');
    $('#sleep-calc').textContent = sleep ? `${Math.floor(sleep / 60)} u ${sleep % 60} min slaap` : '';
  };
  // een slider stopt als de minuten van de sessie (begin- tot eindtijd) op zijn
  const stop = s => {
    const total = span('start_tijd', 'eind_tijd');
    if (!total || !s.classList || !s.classList.contains('slider')) return;
    let others = 0;
    form.querySelectorAll('.slider').forEach(o => { if (o !== s) others += +o.value || 0; });
    const room = Math.floor(Math.max(0, total - others) / (+s.step || 1)) * (+s.step || 1);
    if (+s.value > room) {
      s.value = room;
      if (s.dataset.vol !== '1') try { navigator.vibrate?.(12); } catch {}
      s.dataset.vol = '1';
    } else delete s.dataset.vol;
  };
  form.addEventListener('input', e => { stop(e.target); update(); });
  update();
  // een slider op 0 telt als niet ingevuld
  form.addEventListener('submit', () => {
    const zero = [...form.querySelectorAll('.slider')].filter(s => s.value === '0');
    zero.forEach(s => { s.disabled = true; });
    setTimeout(() => zero.forEach(s => { s.disabled = false; }));
  });

  // kleur van de regel volgt het gekozen resultaat
  form.addEventListener('change', e => {
    if (e.target.name === 'boulder_status') e.target.closest('.boulder').className = 'boulder st-' + e.target.value;
  });
  const count = () => {
    const filled = list => [...list].filter(i => i.value.trim()).length;
    const boulders = +$('#boulders').dataset.imported
      + [...form.querySelectorAll('.boulder')].filter(row => filled(row.querySelectorAll('input'))).length;
    $('#n-boulders').textContent = boulders || '';
    $('#n-workouts').textContent = (form.querySelectorAll('#exercises .wk').length
      + [...form.querySelectorAll('#exercises .workout')].filter(row => row.querySelector('[name=set_oefening]').value).length
      + form.querySelectorAll('#exercises .routine-rij').length) || '';
    form.querySelectorAll('output').forEach(out => {
      const value = form[out.dataset.for].value;
      out.textContent = value ? value.replace('.', ',') : '';
    });
  };
  form.addEventListener('input', count);
  form.addEventListener('change', count);
  count();

  const field = (name, placeholder, label) => {
    const input = document.createElement('input');
    input.name = name;
    input.placeholder = placeholder;
    input.setAttribute('aria-label', label);
    return input;
  };
  $('#add').addEventListener('click', () => {
    $('#exercises').append($('#workout-leeg').content.cloneNode(true));
    $('#exercises').lastElementChild.querySelector('input').focus();
    count();
  });
  // de lijst toont alleen de titel; die volgt wat je typt
  $('#exercises').addEventListener('input', e => {
    if (e.target.name !== 'oefening_titel') return;
    e.target.closest('.wk').querySelector('summary span').textContent = e.target.value.trim() || 'Nieuwe workout';
  });
  $('#exercises').addEventListener('keydown', e => {
    if (e.key !== 'Enter' || e.target.name !== 'oefening_titel') return;
    e.preventDefault();  // niet het hele formulier versturen
    e.target.closest('.wk').querySelector('textarea').focus();
  });
  $('#exercises').addEventListener('change', e => {
    const row = e.target.closest('.workout');
    if (!row) return;
    const part = name => row.querySelector(`[name=set_${name}]`);
    if (e.target.name === 'set_oefening') {
      const own = e.target.value === '__eigen';
      part('eigen').hidden = !own;
      if (own) part('eigen').focus();
    }
    if (e.target.name === 'set_modus') {
      const time = e.target.value === 'tijd';
      part('reps').hidden = time;
      part('sec').hidden = !time;
    }
  });
  $('#exercises').addEventListener('click', e => {
    if (e.target.classList.contains('wk-klaar')) {
      const wk = e.target.closest('.wk');
      // niets ingevuld: geen lege regel in de lijst laten staan
      if ([...wk.querySelectorAll('input, textarea')].every(v => !v.value.trim())) wk.remove();
      else wk.open = false;
      document.activeElement?.blur();
      window.kdBewaar?.();
      count();
      return;
    }
    if (!e.target.classList.contains('weg')) return;
    e.target.closest('.workout, .routine-rij, .wk').remove();
    count();
  });
  $('#add-boulder').addEventListener('click', () => {
    const row = document.createElement('div');
    row.className = 'boulder st-getopt';
    const status = document.createElement('select');
    status.name = 'boulder_status';
    status.setAttribute('aria-label', 'Resultaat');
    status.append(new Option('Flash', 'flash'), new Option('Gedaan', 'getopt', true, true), new Option('Poging', 'poging'));
    row.append(field('boulder_graad', 'graad', 'Graad'), field('boulder_naam', 'naam', 'Naam of notitie'), status);
    $('#boulders').append(row);
    row.firstChild.focus();
  });

  // + bij de urenverdeling klapt een groot tekstvak uit
  form.querySelectorAll('.more-info').forEach(button => button.addEventListener('click', () => {
    const box = button.closest('.block').querySelector('textarea');
    box.hidden = !box.hidden;
    button.setAttribute('aria-expanded', String(!box.hidden));
    if (!box.hidden) box.focus();
  }));

  // drie bladzijdes, samen een formulier
  let step = 1;
  const show = n => {
    if (!$('#next')) return;  // op Vandaag staat alles onder elkaar
    step = n;
    document.querySelectorAll('[data-page]').forEach(page => { page.hidden = +page.dataset.page !== n; });
    document.querySelectorAll('[data-step]').forEach(tab => tab.classList.toggle('on', +tab.dataset.step === n));
    $('#next').hidden = n === 3;
    $('#finish').hidden = n !== 3;
    if ($('#del')) $('#del').hidden = n !== 1;
    $('.sheet').scrollTop = 0;
  };
  document.querySelectorAll('[data-step]').forEach(tab => tab.addEventListener('click', () => show(+tab.dataset.step)));
  $('#next')?.addEventListener('click', () => show(step + 1));
  // ongeldig veld op een andere bladzijde: eerst daarheen
  form.addEventListener('invalid', e => {
    show(+e.target.closest('[data-page]')?.dataset.page);
    for (let d = e.target.closest('details'); d; d = d.parentElement.closest('details')) d.open = true;
  }, true);
  show(1);

  $('#del')?.addEventListener('submit', e => {
    if (!confirm('Deze training verwijderen?')) e.preventDefault();
  });
}

// de training die de sessietimer aanmaakt: elke minuut bijwerken (op elke pagina), weghalen bij annuleren
const kdSession = (() => {
  const meta = name => document.querySelector(`meta[name=${name}]`)?.content;
  const user = meta('kd-user'), csrf = meta('kd-csrf');
  if (!user) return { tick() {}, discard() {} };
  const KEY = 'kd-sessie-' + user;
  const read = () => { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } };
  const write = run => { try { localStorage.setItem(KEY, JSON.stringify(run)); } catch {} };
  const post = (url, body = {}) => {
    const form = new FormData();
    form.set('csrf', csrf);
    Object.entries(body).forEach(([k, v]) => form.set(k, v));
    return fetch(url, { method: 'POST', body: form, keepalive: true });
  };
  const WEG = 'kd-sessie-weg-' + user;  // geannuleerd: niet terughalen, ook niet als de server het nog niet weet
  const discard = id => {
    if (!(id > 0)) return;
    try { localStorage.setItem(WEG, id); } catch {}
    post(`/sessie/${id}/weg`).catch(() => {});
  };
  // app weggeswipet en de timer is kwijt (of loopt achter): terughalen van de server
  try {
    const server = JSON.parse(document.querySelector('#sessie')?.dataset.run || 'null');
    if (server) {
      const lokaal = read(), open = JSON.parse(localStorage.getItem('kd-sessie-open-' + user) || 'null');
      if (+localStorage.getItem(WEG) === server.id) discard(server.id);
      else if (open?.concept !== server.id &&
        (!lokaal || (lokaal.start === server.start && server.v > (lokaal.v || 0)))) write(server);
    }
  } catch {}
  let busy = false;
  const tick = async () => {
    const run = read();
    if (!run || busy || run.id === -1) return;
    const minute = Math.floor((Date.now() - run.start) / 60000);
    const marks = JSON.stringify(run.marks || []);
    if (run.id && minute <= (run.sync ?? 0) && marks === (run.gemeld || '[]')) return;
    busy = true;
    try {
      const res = await post('/sessie/bijwerken', { start: run.start, id: run.id || '', marks, v: run.v || 0 });
      if (!res.ok || res.redirected) return;
      const d = await res.json();
      const now = read();
      if (!now) return d.id && discard(d.id);  // ondertussen geannuleerd
      if (now.start !== run.start) return;
      now.id = d.id || -1;  // -1: de training is weggehaald, niet opnieuw aanmaken
      now.sync = minute;
      now.gemeld = marks;
      write(now);
    } catch {} finally { busy = false; }
  };
  setInterval(tick, 5000);
  addEventListener('pageshow', tick);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) tick(); });
  tick();
  return { tick, discard };
})();

// sessietimer (pagina Vandaag): starten, onderdelen loggen en stoppen
if ($('#sessie')) {
  const button = $('#sessie'), label = button.querySelector('span'), panel = $('#onderdelen'), log = $('#sessie-log');
  const KEY = 'kd-sessie-' + button.dataset.user, OPEN = 'kd-sessie-open-' + button.dataset.user;
  const read = key => { try { return JSON.parse(localStorage.getItem(key)); } catch { return null; } };
  const clock = ms => {
    const s = Math.max(0, Math.floor(ms / 1000)), h = Math.floor(s / 3600);
    return `${h ? h + ':' : ''}${String(Math.floor(s / 60) % 60).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
  };
  // minuten per onderdeel: de tijd sinds de vorige afvinking
  const totals = run => {
    const out = {};
    let last = run.start;
    (run.marks || []).forEach(([key, t]) => { if (key) out[key] = (out[key] || 0) + (t - last) / 60000; last = t; });
    return out;
  };
  const finish = async o => {
    const body = new FormData();
    body.set('csrf', document.querySelector('meta[name=kd-csrf]').content);
    body.set('start', o.start); body.set('eind', o.end); body.set('blokken', o.blokken || '');
    body.set('tijdlijn', o.tijdlijn || ''); body.set('hr', o.hr || '');
    try {
      const res = await fetch(`/sessie/${o.concept}/klaar`, { method: 'POST', body });
      if (!res.ok || res.redirected) throw 0;
      localStorage.removeItem(OPEN);
      location.reload();
    } catch { alert('Opslaan lukte niet. Controleer je verbinding en tik op "Sessie opslaan".'); draw(); }
  };
  const draw = () => {
    const run = read(KEY), open = read(OPEN);
    button.hidden = !!run;
    $('#sessie-log').hidden = $('#sessie-stop').hidden = !run;
    $('#sessie-tijd').textContent = clock(run ? Date.now() - run.start : 0);
    label.textContent = open ? 'Sessie opslaan' : 'Start sessie';
    if (!run) panel.hidden = true;
    log.textContent = panel.hidden ? '+ Log onderdeel' : 'Annuleren';
    log.classList.toggle('open', !panel.hidden);
    log.setAttribute('aria-expanded', !panel.hidden);
    if (run && !panel.hidden) {
      const done = totals(run);
      // de tijd die je nu aan een onderdeel geeft: sinds de vorige afvinking (of de start)
      const since = run.marks?.length ? run.marks[run.marks.length - 1][1] : run.start;
      $('#paneel-tijden').textContent = `${Math.max(0, Math.round((Date.now() - since) / 60000))} min te verdelen`;
      panel.querySelectorAll('.onderdeel').forEach(row => {
        const m = done[row.dataset.key];
        row.classList.toggle('klaar', !!m);
        row.querySelector('small').textContent = m ? `${Math.max(1, Math.round(m))} min` : '';
        row.querySelector('.wis').hidden = !m;
      });
    }
  };
  button.addEventListener('click', async () => {
    const run = read(KEY), open = read(OPEN);
    if (!run && open) return finish(open);
    if (!run) {
      try { localStorage.setItem(KEY, JSON.stringify({ start: Date.now(), marks: [] })); } catch { return alert('Bewaren op dit apparaat lukt niet.'); }
      draw();
      await window.kdBewaar?.();
      await kdSession.tick();  // maakt de training aan
      return location.reload();  // het logboek hoort nu bij deze sessie
    }
  });
  log.addEventListener('click', () => { panel.hidden = !panel.hidden; draw(); });
  $('#sessie-stop').addEventListener('click', () => stop());
  // kies wat je net deed; het venster sluit
  $('#paneel-lijst').addEventListener('click', e => {
    const row = e.target.closest('.onderdeel'), run = read(KEY);
    if (!row || !run) return;
    if (e.target.closest('.wis')) {
      // onkiezen: de tijd telt nergens meer mee; was het de laatste keuze, dan is hij weer te verdelen
      run.marks = (run.marks || []).map(([k, t]) => [k === row.dataset.key ? null : k, t]);
      while (run.marks.length && !run.marks[run.marks.length - 1][0]) run.marks.pop();
    } else {
      run.marks = [...(run.marks || []), [row.dataset.key, Date.now()]];
      panel.hidden = true;
    }
    run.v = Date.now();
    try { localStorage.setItem(KEY, JSON.stringify(run)); } catch {}
    draw();
    kdSession.tick();
  });
  const stop = async () => {
    await window.kdBewaar?.();
    await kdSession.tick();
    const run = read(KEY);
    if (!run) return;
    const end = Date.now();
    if (end - run.start < 60000) {
      if (confirm('Deze sessie duurt nog geen minuut. Stoppen en weggooien?')) {
        kdSession.discard(run.id);  // de training verdwijnt weer
        try { localStorage.removeItem(KEY); } catch {}
        draw();
      }
      return;
    }
    const blokken = Object.entries(totals(run)).map(([k, m]) => `${k}:${Math.max(1, Math.round(m))}`).join(',');
    const tijdlijn = (run.marks || []).map(([k, t], i) => k && `${k}:${i ? run.marks[i - 1][1] : run.start}:${t}`).filter(Boolean).join(',');
    const saved = { start: run.start, end, blokken, tijdlijn, hr: window.kdMetingen?.(run) || '', concept: run.id };
    try { localStorage.removeItem(KEY); if (run.id > 0) localStorage.setItem(OPEN, JSON.stringify(saved)); } catch {}
    if (run.id > 0) return finish(saved);
    draw();
  };
  $('#paneel-annuleer').addEventListener('click', () => {
    const run = read(KEY);
    if (!run || !confirm('Sessie annuleren? Ingevulde gegevens blijven bewaard.')) return;
    kdSession.discard(run.id);
    try { localStorage.removeItem(KEY); } catch {}
    draw();
  });
  setInterval(draw, 1000);
  addEventListener('pageshow', draw);
  draw();
}

if ($('#coach') && $('#weeks')) {
  const weeks = $('#weeks'), mode = $('#mode'), question = $('#question'), send = $('#send');
  const soortBox = $('#soort'), providerSelect = $('#provider');
  const history_ = [];
  let soort = 'coach';
  const store = (key, value) => { try { localStorage.setItem(key, value); } catch {} };
  const setTab = () => soortBox.querySelectorAll('button').forEach(b => {
    const on = b.dataset.soort === soort;
    b.classList.toggle('on', on);
    b.setAttribute('aria-selected', on ? 'true' : 'false');
  });

  try {
    weeks.value = localStorage.getItem('kd-weken') || '4';
    mode.value = localStorage.getItem('kd-stand') || 'snel';
    soort = localStorage.getItem('kd-soort') || 'coach';
    const saved = localStorage.getItem('kd-provider');
    if (providerSelect && saved && [...providerSelect.options].some(o => o.value === saved)) providerSelect.value = saved;
  } catch {}
  if (!weeks.value) weeks.value = '4';
  if (soort !== 'onderzoek') soort = 'coach';
  setTab();

  const showSoort = () => {
    $('#intro').textContent = soort === 'onderzoek'
      ? 'Vraag over klimonderzoek, training en herstel.'
      : 'Je coach kijkt mee met je trainingen.';
    question.placeholder = soort === 'onderzoek' ? 'Stel een onderzoeksvraag' : 'Stel een vraag';
  };
  const clearChat = () => {
    history_.length = 0;
    document.querySelectorAll('#chat .bubble').forEach(b => b.remove());
    $('#empty').hidden = false;
  };

  // [2] in een antwoord wordt een link naar die bron
  const fill = (el, text) => {
    el.textContent = '';
    text.split(/(\[\d+\])/).forEach((part, i) => {
      if (!(i % 2)) return el.append(part);
      const a = document.createElement('a');
      a.href = '/onderzoek#bron-' + part.slice(1, -1);
      a.textContent = part;
      el.append(a);
    });
  };

  const bubble = (who, text) => {
    $('#empty').hidden = true;
    const p = document.createElement('p');
    p.className = 'bubble ' + who;
    p.textContent = text;
    $('#chat').append(p);
    p.scrollIntoView({ block: 'nearest' });
    return p;
  };
  const count = async () => {
    const res = await fetch('/ai/aantal?weken=' + weeks.value);
    if (res.redirected) return location.reload();
    const n = (await res.json()).aantal;
    $('#count').textContent = soort === 'onderzoek'
      ? `${n} ${n === 1 ? 'training' : 'trainingen'} als context`
      : `${n} ${n === 1 ? 'training' : 'trainingen'} in deze periode`;
  };
  soortBox.querySelectorAll('button').forEach(b => b.addEventListener('click', () => {
    if (b.dataset.soort === soort) return;
    soort = b.dataset.soort;
    store('kd-soort', soort);
    setTab();
    showSoort();
    clearChat();
    count();
  }));
  providerSelect?.addEventListener('change', () => store('kd-provider', providerSelect.value));
  weeks.addEventListener('change', () => { clearChat(); store('kd-weken', weeks.value); count(); });
  mode.addEventListener('change', () => store('kd-stand', mode.value));

  const ask = async (bericht = null) => {
    const text = (bericht ?? question.value).trim();
    if (!text) return question.focus();
    if (send.disabled) return;
    send.disabled = true;
    question.value = '';
    bubble('me', text);
    const reply = bubble('bot wait', 'Even denken…');
    const body = new FormData();
    body.set('csrf', $('#csrf').value);
    body.set('weken', weeks.value);
    body.set('stand', mode.value);
    if (providerSelect) body.set('provider', providerSelect.value);
    body.set('soort', soort);
    body.set('vraag', text);
    body.set('gesprek', JSON.stringify(history_.slice(-6)));
    let answer;
    const stop = new AbortController();
    const timer = setTimeout(() => stop.abort(), 180000);
    try {
      const res = await fetch('/ai/vraag', { method: 'POST', body, signal: stop.signal });
      const raw = await res.text();
      let data = null;
      try { data = JSON.parse(raw); } catch {}
      if (data) {
        answer = data.antwoord;
        fill(reply, answer || data.fout || 'Onbekende fout. Probeer opnieuw.');
        // wat de coach in je agenda of bij Mijn oefeningen heeft gezet
        if (answer && Array.isArray(data.acties) && data.acties.length) {
          const box = document.createElement('div');
          box.className = 'acties';
          data.acties.forEach(a => {
            if (typeof a.href !== 'string' || !a.href.startsWith('/') || a.href.startsWith('//')) return;
            const link = document.createElement('a');
            link.href = a.href;
            link.textContent = '✓ ' + a.tekst;
            box.append(link);
          });
          reply.after(box);
        }
      } else if (res.redirected) {
        reply.textContent = 'Je sessie is verlopen. Herlaad de pagina.';
      } else if (res.status === 504 || res.status === 524) {
        reply.textContent = 'Het AI-model deed er te lang over. Probeer opnieuw of kies "Snel".';
      } else {
        reply.textContent = `De server gaf fout ${res.status}. Probeer het opnieuw.`;
      }
    } catch {
      reply.textContent = 'Geen verbinding of het duurde te lang. Probeer opnieuw.';
    } finally {
      clearTimeout(timer);
      // Ook bij een netwerk-/parsefout de laadstatus altijd opruimen en opnieuw verzenden toelaten.
      reply.classList.remove('wait');
      send.disabled = false;
    }
    if (answer) history_.push({ role: 'user', content: text }, { role: 'assistant', content: answer });
    else question.value = text;
    reply.scrollIntoView({ block: 'start' });
  };
  send.addEventListener('click', ask);
  window.kdCoachVraag = tekst => ask(tekst);

  showSoort();
  count();
}

// profielfoto meteen uploaden na het kiezen
const photo = $('#photo');
if (photo) {
  photo.querySelector('.upload').hidden = true;
  photo.querySelector('[type=file]').addEventListener('change', () => photo.requestSubmit(photo.querySelector('.upload')));
}

// Data-knop: in de browser een eigen knop, in de app de glazen knop (die roept window.kdData aan)
(() => {
  const csrf = document.querySelector('meta[name=kd-csrf]')?.content;
  if (!csrf) return;
  const bridge = window.webkit?.messageHandlers?.kd, vorm = document.querySelector('.data-knop');
  const toon = tekst => {
    let el = document.querySelector('.data-melding');
    if (!el) { el = document.body.appendChild(document.createElement('p')); el.className = 'data-melding'; }
    el.textContent = tekst;
    setTimeout(() => el.remove(), 4000);
  };
  window.kdData = async tekst => {
    let ok = false, melding = 'Versturen lukte niet: ' + tekst;
    try {
      await window.kdBewaar?.();  // anders overschrijft het logboek straks de nieuwe gegevens
      const body = new FormData();
      body.set('csrf', csrf); body.set('tekst', tekst);
      const res = await fetch('/data', { method: 'POST', body, headers: { Accept: 'application/json' } });
      ({ ok, melding } = await res.json());
    } catch {}
    if (bridge) bridge.postMessage({ kind: 'data', ok, melding });
    else { try { sessionStorage.setItem('kd-melding', melding); } catch {} if (!ok) toon(melding); }
    if (ok) location.reload();
  };
  try { const m = sessionStorage.getItem('kd-melding'); if (m) { sessionStorage.removeItem('kd-melding'); toon(m); } } catch {}
  if (!vorm) return;
  const knop = vorm.querySelector('button'), veld = vorm.querySelector('input');
  const zet = open => { vorm.classList.toggle('open', open); veld.tabIndex = open ? 0 : -1; veld.value = open ? veld.value : ''; if (!open) veld.blur(); };
  veld.tabIndex = -1;
  knop.addEventListener('click', () => {
    if (vorm.dataset.ai && vorm.classList.contains('open')) { vorm.requestSubmit(); return; }
    if (vorm.dataset.coach) { location.href = vorm.dataset.coach; return; }
    const open = !vorm.classList.contains('open'); zet(open); if (open) veld.focus();
  });
  vorm.addEventListener('submit', e => {
    e.preventDefault();
    const tekst = veld.value.trim();
    if (!tekst) return;
    zet(false);
    if (vorm.dataset.ai) window.kdCoachVraag?.(tekst);
    else { toon('Verwerken…'); window.kdData(tekst); }
  });
  // boven het schermtoetsenbord blijven
  window.visualViewport?.addEventListener('resize', () => {
    const toetsen = innerHeight - visualViewport.height;
    vorm.style.transform = toetsen > 100 ? `translateY(${-toetsen + 60}px)` : '';
  });
})();

/* Pagina-titel vast bovenaan bij scrollen */
(() => {
  const bar = document.querySelector('.scroll-titel span');
  const h1 = document.querySelector('main h1.titel, main h1');
  if (!bar || !h1) return;
  bar.textContent = h1.textContent.trim();
  const io = new IntersectionObserver(([e]) => {
    document.documentElement.classList.toggle('titel-vast', !e.isIntersecting);
  }, { rootMargin: 'calc(-1 * (env(safe-area-inset-top) + 48px)) 0px 0px 0px', threshold: 0 });
  io.observe(h1);
})();
