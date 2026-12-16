// vragenlijst na de sessietimer: één grote vraag per scherm, antwoord eronder
(() => {
  const root = document.getElementById('vragen');
  if (!root) return;
  const $ = s => root.querySelector(s);
  const form = $('#vl');
  const steps = [...form.querySelectorAll('[data-q]')];
  const make = (tag, props = {}, ...kids) => {
    const e = Object.assign(document.createElement(tag), props);
    e.append(...kids);
    return e;
  };
  const hidden = (name, value) => make('input', { type: 'hidden', name, value: value ?? '' });
  let at = 0;

  const show = n => {
    at = Math.max(0, Math.min(steps.length - 1, n));
    steps.forEach((s, i) => { s.hidden = i !== at; });
    $('#vl-teller').textContent = `${at + 1} / ${steps.length}`;
    $('#vl-balk').style.width = `${100 * (at + 1) / steps.length}%`;
    $('#vl-terug').disabled = at === 0;
    $('#vl-volgende').textContent = at === steps.length - 1 ? 'Bewaar sessie' : 'Volgende';
    scrollTo(0, 0);
  };
  const next = () => {
    if (at < steps.length - 1) return show(at + 1);
    clearPending();
    // een slider op 0 telt als niet ingevuld
    form.querySelectorAll('.slider').forEach(s => { if (s.value === '0') s.disabled = true; });
    form.requestSubmit ? form.requestSubmit() : form.submit();
  };
  const clearPending = () => { try { localStorage.removeItem('kd-sessie-open-' + root.dataset.user); } catch {} };
  $('#vl-volgende').addEventListener('click', next);
  $('#vl-terug').addEventListener('click', () => show(at - 1));
  $('#vl-stop').addEventListener('click', e => {
    if (!confirm('Vragenlijst weggooien? Je antwoorden gaan verloren.')) return e.preventDefault();
    clearPending();
    // ook de training die de timer aanmaakte verwijderen
    const concept = root.dataset.concept, csrf = document.querySelector('meta[name=kd-csrf]')?.content;
    if (!concept || !csrf) return;
    e.preventDefault();
    const href = e.currentTarget.href, body = new FormData();
    body.set('csrf', csrf);
    fetch(`/sessie/${concept}/weg`, { method: 'POST', body, keepalive: true }).catch(() => {}).finally(() => { location.href = href; });
  });
  form.addEventListener('keydown', e => {
    if (e.key === 'Enter' && e.target.tagName === 'INPUT' && e.target.type !== 'range') { e.preventDefault(); if (e.target.id.indexOf('vl-w-') !== 0) next(); }
  });
  form.addEventListener('invalid', e => {  // een ongeldig antwoord: ga naar die vraag
    const i = steps.findIndex(s => s.contains(e.target));
    if (i >= 0) show(i);
  }, true);

  // typekeuze: tik is genoeg
  // urenverdeling
  const total = +root.dataset.minuten;
  let active = null;
  const paint = () => {
    const sliders = [...form.querySelectorAll('.slider')];
    let used = sliders.reduce((n, s) => n + +s.value, 0);
    // alle sliders lopen over de sessietijd; samen kunnen ze niet meer dan de sessie zijn
    if (active && used > total) { active.value = Math.max(0, +active.value - (used - total)); used = sliders.reduce((n, s) => n + +s.value, 0); }
    sliders.forEach(s => {
      s.max = Math.max(5, total);
      s.style.setProperty('--fill', (100 * s.value / s.max) + '%');
      s.parentElement.querySelector('.min-out').textContent = +s.value ? `${s.value} min` : '–';
    });
    const out = $('#vl-verdeeld');
    out.textContent = `${used} van ${total} minuten verdeeld`;
    out.classList.toggle('error', used > total);
  };
  form.addEventListener('input', e => {
    const slider = e.target.classList.contains('slider') ? e.target : null;
    if (slider) {
      active = slider;
      if (slider.dataset.last !== slider.value && +slider.value % 5 === 0) try { navigator.vibrate?.(6); } catch {}
    }
    paint();
    if (slider) slider.dataset.last = slider.value;  // na het begrenzen, anders omzeilt dezelfde waarde de grens
    active = null;
  });
  paint();
  form.querySelectorAll('.more-info').forEach(b => b.addEventListener('click', () => {
    const box = b.closest('.block').querySelector('textarea');
    box.hidden = !box.hidden;
    b.setAttribute('aria-expanded', String(!box.hidden));
    if (!box.hidden) box.focus();
  }));

  // sterren
  const label = v => `${v} ${v === '1' ? 'ster' : 'sterren'}`;
  form.querySelectorAll('.stars input').forEach(i => i.addEventListener('change', () => {
    form.querySelector(`[data-for="${i.name}"]`).textContent = label(i.value);
  }));

  // boulders die ontbreken
  const boulders = $('#vl-boulders');
  const colour = (row, status) => { row.className = 'boulder vl-boulder st-' + status; };
  $('#vl-boulder-add').addEventListener('click', () => {
    const row = make('div', {},
      make('input', { name: 'boulder_graad', placeholder: 'graad', maxLength: 10 }),
      make('input', { name: 'boulder_naam', placeholder: 'naam', maxLength: 120 }),
      (() => { const s = make('select', { name: 'boulder_status' }, new Option('Flash', 'flash'), new Option('Gedaan', 'getopt'), new Option('Poging', 'poging')); s.value = 'getopt'; s.addEventListener('change', () => colour(row, s.value)); return s; })(),
      make('button', { type: 'button', className: 'x', textContent: '×', ariaLabel: 'Verwijderen', onclick: () => { row.remove(); } }));
    colour(row, 'getopt');
    boulders.append(row);
    const geen = $('#vl-geen-boulders');
    if (geen) geen.hidden = true;
    row.querySelector('input').focus();
  });

  // workouts als nette kaarten
  const list = $('#vl-werk');
  const sync = () => { $('#vl-geen-werk').hidden = list.children.length > 0; };
  const card = w => {
    const timed = !!w.sec && !w.reps;
    const bits = [`${w.sets || 1} × ${timed ? w.sec + ' sec' : (w.reps || 0) + ' reps'}`];
    if (w.kg) bits.push(`${+w.kg} kg`);
    const li = make('li', { className: 'werk-kaart' },
      make('div', {}, make('b', { textContent: w.naam }), make('small', { textContent: bits.join(' · ') })),
      make('button', { type: 'button', className: 'x', textContent: '×', ariaLabel: `${w.naam} verwijderen`, onclick: () => { li.remove(); sync(); } }),
      hidden('set_oefening', '__eigen'), hidden('set_eigen', w.naam), hidden('set_modus', timed ? 'tijd' : 'reps'),
      hidden('set_sets', w.sets), hidden('set_reps', timed ? '' : w.reps), hidden('set_sec', timed ? w.sec : ''), hidden('set_kg', w.kg));
    list.append(li);
    sync();
  };
  // sets uit een routine worden één kaart met de naam van de routine
  const routineCard = (name, sets) => {
    const total = sets.reduce((sum, w) => sum + (w.sets || 1), 0);
    const li = make('li', { className: 'werk-kaart' },
      make('div', {}, make('b', { textContent: name }), make('small', { textContent: `${sets.length} oefening${sets.length === 1 ? '' : 'en'} · ${total} sets` })),
      make('button', { type: 'button', className: 'x', textContent: '×', ariaLabel: `${name} verwijderen`, onclick: () => { li.remove(); sync(); } }),
      hidden('routine', name));
    sets.forEach(w => {
      const timed = !!w.sec && !w.reps;
      li.append(hidden('set_oefening', '__eigen'), hidden('set_eigen', w.naam), hidden('set_modus', timed ? 'tijd' : 'reps'),
        hidden('set_sets', w.sets), hidden('set_reps', timed ? '' : w.reps), hidden('set_sec', timed ? w.sec : ''), hidden('set_kg', w.kg));
    });
    list.append(li);
    sync();
  };
  const groups = new Map();
  JSON.parse($('#vl-data').textContent).sets.forEach(w => {
    if (!w.routine) return card(w);
    if (!groups.has(w.routine)) groups.set(w.routine, []);
    groups.get(w.routine).push(w);
  });
  groups.forEach((sets, name) => routineCard(name, sets));
  sync();
  const panel = $('#vl-werk-form');
  $('#vl-werk-open').addEventListener('click', () => { panel.hidden = !panel.hidden; if (!panel.hidden) $('#vl-w-naam').focus(); });
  $('#vl-w-modus').addEventListener('change', e => { $('#vl-w-eenheid').textContent = e.target.value === 'tijd' ? 'sec' : 'reps'; });
  $('#vl-w-add').addEventListener('click', () => {
    const naam = $('#vl-w-naam').value.trim(), timed = $('#vl-w-modus').value === 'tijd';
    const sets = Math.round(+$('#vl-w-sets').value), doel = Math.round(+$('#vl-w-doel').value), kg = $('#vl-w-kg').value.trim();
    if (!naam || !(sets >= 1 && sets <= 100) || !(doel >= 1 && doel <= (timed ? 7200 : 1000))) return $('#vl-w-naam').focus();
    card({ naam, sets, reps: timed ? null : doel, sec: timed ? doel : null, kg: kg === '' ? null : +kg });
    $('#vl-w-naam').value = '';
    panel.hidden = true;
  });

  show(0);
})();
