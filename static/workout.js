(() => {
  const el = id => document.getElementById(id);
  const root = el('wo');
  if (!root) return;
  const data = JSON.parse(el('wo-data').textContent);
  const KEY = 'kd-live-' + root.dataset.user;
  const RING = 2 * Math.PI * 54;
  const keep = () => { try { localStorage.setItem(KEY, JSON.stringify(state)); } catch {} };
  const forget = () => { try { localStorage.removeItem(KEY); } catch {} };
  const now = () => Date.now();
  const clock = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
  const make = (tag, props = {}, ...children) => {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children);
    return node;
  };
  let plan = [];        // gekozen oefeningen voor de start
  let state = null;     // lopende workout
  let ticker = 0;

  // ---------- samenstellen ----------
  const numberField = (item, key, label, min, max) => {
    const input = make('input', { type: 'number', min, max, step: key === 'kg' ? 'any' : 1, value: item[key] ?? '', placeholder: key === 'kg' ? '0' : '' });
    input.inputMode = key === 'kg' ? 'decimal' : 'numeric';
    input.addEventListener('input', () => { item[key] = input.value === '' ? null : +input.value; });
    return make('label', {}, make('small', { textContent: label }), input);
  };
  const drawPlan = () => {
    el('wo-list').replaceChildren(...plan.map((item, i) => {
      const remove = make('button', { type: 'button', className: 'x', textContent: '×' });
      remove.setAttribute('aria-label', 'Verwijder ' + item.naam);
      remove.addEventListener('click', () => { plan.splice(i, 1); drawPlan(); });
      const mode = make('select', {}, new Option('Reps', 'reps'), new Option('Tijd', 'tijd'));
      mode.value = item.modus;
      mode.addEventListener('change', () => { item.modus = mode.value; item.doel = mode.value === 'tijd' ? 10 : 8; drawPlan(); });
      return make('div', { className: 'plan' },
        make('div', { className: 'plan-top' }, make('b', { textContent: item.naam }), remove),
        make('div', { className: 'plan-fields' },
          make('label', {}, make('small', { textContent: 'soort' }), mode),
          numberField(item, 'sets', 'sets', 1, 20),
          numberField(item, 'doel', item.modus === 'tijd' ? 'sec' : 'reps', 1, item.modus === 'tijd' ? 7200 : 1000),
          numberField(item, 'kg', 'kg', -200, 500),
          numberField(item, 'rust', 'rust s', 0, 900)));
    }));
    el('wo-start').disabled = !plan.length;
  };
  const load = (items, soort) => {
    plan = items.map(i => ({ ...i }));
    if (soort) el('wo-soort').value = soort;
    drawPlan();
    el('wo-start').scrollIntoView({ block: 'nearest', behavior: 'smooth' });
  };
  root.querySelectorAll('[data-schema]').forEach(b => b.addEventListener('click', () => {
    const s = data.schemas[+b.dataset.schema];
    load(s.items, s.soort);
  }));
  root.querySelectorAll('[data-eerder]').forEach(b => b.addEventListener('click', () => {
    const s = data.eerder[+b.dataset.eerder];
    load(s.items, s.soort);
  }));
  const add = naam => {
    plan.push({ naam, modus: 'reps', sets: 3, doel: 8, rust: 90, kg: null });
    drawPlan();
  };
  el('wo-add').addEventListener('change', e => {
    const value = e.target.value;
    el('wo-own').hidden = value !== '__eigen';
    if (value === '__eigen') el('wo-own-name').focus();
    else if (value) { add(value); e.target.value = ''; }
  });
  el('wo-own-add').addEventListener('click', () => {
    const name = el('wo-own-name').value.trim();
    if (!name) return el('wo-own-name').focus();
    add(name);
    el('wo-own-name').value = '';
    el('wo-own').hidden = true;
    el('wo-add').value = '';
  });

  // ---------- geluid en scherm aan ----------
  let audio = null, lock = null;
  const unlockAudio = () => {
    try { audio = audio || new (window.AudioContext || window.webkitAudioContext)(); audio.resume(); } catch {}
  };
  const beep = (times = 1) => {
    navigator.vibrate?.(200);
    if (!audio) return;
    for (let i = 0; i < times; i++) {
      const osc = audio.createOscillator(), gain = audio.createGain();
      osc.frequency.value = 880;
      gain.gain.value = 0.25;
      osc.connect(gain).connect(audio.destination);
      osc.start(audio.currentTime + i * 0.25);
      osc.stop(audio.currentTime + i * 0.25 + 0.15);
    }
  };
  const awake = async () => { try { lock = await navigator.wakeLock?.request('screen'); } catch {} };
  document.addEventListener('visibilitychange', () => { if (!document.hidden && state && !el('wo-live').hidden) awake(); });

  // ---------- opslaan bij de dag ----------
  let saving = false, again = false, result = null, failed = '';
  const payload = () => JSON.stringify(state.done.map(d => ({ naam: d.naam, reps: d.reps ?? null, sec: d.sec ?? null, kg: d.kg })));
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
      status('Opslaan…');
      try {
        const res = await fetch('/workouts/opslaan', { method: 'POST', body });
        if (res.redirected) throw new Error('Je sessie is verlopen. Log opnieuw in.');
        if (!res.ok) throw new Error('Opslaan lukte niet (fout ' + res.status + ').');
        result = await res.json();
        status(state.done.length ? 'Opgeslagen ✓' : '');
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
    ['pick', 'live', 'end'].forEach(v => { el('wo-' + v).hidden = v !== name; });
    scrollTo(0, 0);
  };
  const item = () => state.items[state.pos];
  const doneFor = i => state.done.filter(d => d.i === i).length;
  const ring = (circle, part) => {
    circle.setAttribute('stroke-dasharray', RING);
    circle.setAttribute('stroke-dashoffset', RING * (1 - Math.max(0, Math.min(1, part))));
  };
  const draw = () => {
    const it = item(), n = doneFor(state.pos), time = it.modus === 'tijd';
    el('wo-name').textContent = it.naam;
    el('wo-set').textContent = n >= it.sets ? `${n} van ${it.sets} sets gedaan` : `Set ${n + 1} van ${it.sets}`;
    el('wo-step').textContent = `${state.pos + 1}/${state.items.length}`;
    el('wo-doel-label').textContent = time ? 'seconden' : 'reps';
    el('wo-in-doel').value = it.doel ?? '';
    el('wo-in-kg').value = it.kg ?? '';
    el('wo-timer').hidden = !time;
    el('wo-rest').hidden = !state.rest;
    el('wo-work').hidden = !!state.rest;
    el('wo-dots').replaceChildren(...Array.from({ length: Math.max(it.sets, n) }, (_, i) =>
      make('i', { className: i < n ? 'on' : '' })));
    el('wo-prev').disabled = state.pos === 0;
    el('wo-next').disabled = state.pos === state.items.length - 1;
    el('wo-undo').disabled = !state.done.length;
    tick();
  };
  const finishSet = value => {
    const it = item();
    state.done.push({ i: state.pos, naam: it.naam, [it.modus === 'tijd' ? 'sec' : 'reps']: value, kg: it.kg });
    state.last = now();
    state.timer = null;
    // volgende oefening zoeken als deze vol is
    let next = state.pos;
    if (doneFor(state.pos) >= it.sets) {
      next = state.items.findIndex((other, i) => doneFor(i) < other.sets);
    }
    if (next === -1) { keep(); return end(); }
    state.pos = next;
    state.rest = it.rust > 0 ? { until: now() + it.rust * 1000, total: it.rust } : null;
    keep();
    draw();
    save();
  };
  const tick = () => {
    if (!state || el('wo-live').hidden) return;
    el('wo-clock').textContent = clock((now() - state.start) / 1000);
    if (state.rest) {
      const left = (state.rest.until - now()) / 1000;
      if (left <= 0) {
        state.rest = null;
        keep();
        beep(2);
        return draw();
      }
      el('wo-rest-time').textContent = clock(Math.ceil(left));
      ring(el('wo-rest-ring'), left / state.rest.total);
      return;
    }
    const it = item();
    if (it.modus !== 'tijd') { el('wo-done').textContent = 'Set klaar'; return; }
    const t = state.timer;
    if (!t) {
      el('wo-time').textContent = it.doel || 0;
      el('wo-phase').textContent = 'seconden';
      el('wo-done').textContent = 'Start timer';
      return ring(el('wo-ring'), 1);
    }
    const ready = (t.go - now()) / 1000;
    if (ready > 0) {
      el('wo-time').textContent = Math.ceil(ready);
      el('wo-phase').textContent = 'klaar maken';
      el('wo-done').textContent = 'Annuleer';
      return ring(el('wo-ring'), 1);
    }
    if (!t.started) { t.started = true; beep(1); }
    const left = t.doel + ready;
    if (left <= 0) { beep(3); return finishSet(t.doel); }
    el('wo-time').textContent = Math.ceil(left);
    el('wo-phase').textContent = 'vasthouden';
    el('wo-done').textContent = 'Stop';
    ring(el('wo-ring'), left / t.doel);
  };
  const run = () => {
    view('live');
    awake();
    clearInterval(ticker);
    ticker = setInterval(tick, 200);
    draw();
  };

  el('wo-start').addEventListener('click', () => {
    const items = plan.map(i => ({
      ...i,
      sets: Math.min(20, Math.max(1, Math.round(i.sets || 1))),
      doel: Math.max(1, Math.round(i.doel || 1)),
      rust: Math.min(900, Math.max(0, Math.round(i.rust || 0))),
    }));
    const id = Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, '0')).join('');
    state = { id, soort: el('wo-soort').value, start: now(), last: 0, items, pos: 0, done: [], rest: null, timer: null };
    result = null;
    unlockAudio();
    keep();
    run();
  });
  el('wo-done').addEventListener('click', () => {
    unlockAudio();
    const it = item();
    if (it.modus !== 'tijd') {
      if (!(it.doel >= 1)) return el('wo-in-doel').focus();
      return finishSet(Math.round(it.doel));
    }
    const t = state.timer;
    if (!t) {
      if (!(it.doel >= 1)) return el('wo-in-doel').focus();
      state.timer = { go: now() + 5000, doel: Math.round(it.doel) };
      return tick();
    }
    const held = Math.floor((now() - t.go) / 1000);
    if (held >= 1) return finishSet(Math.min(held, t.doel));
    state.timer = null;
    tick();
  });
  const setValue = (key, value) => {
    if (value !== null) {
      value = key === 'kg' ? Math.min(500, Math.max(-200, value)) : Math.min(item().modus === 'tijd' ? 7200 : 1000, Math.max(1, Math.round(value)));
    }
    item()[key] = value;
    keep();
  };
  root.querySelectorAll('[data-step]').forEach(b => b.addEventListener('click', () => {
    if (state.timer) return;
    const key = b.dataset.step;
    setValue(key, (item()[key] || 0) + +b.dataset.by);
    draw();
  }));
  ['doel', 'kg'].forEach(key => el('wo-in-' + key).addEventListener('change', e => {
    setValue(key, e.target.value === '' ? null : +e.target.value);
    draw();
  }));
  el('wo-rest-more').addEventListener('click', () => {
    state.rest.until += 15000;
    state.rest.total += 15;
    keep();
    tick();
  });
  el('wo-rest-skip').addEventListener('click', () => { state.rest = null; keep(); draw(); });
  const move = by => {
    state.pos = Math.min(state.items.length - 1, Math.max(0, state.pos + by));
    state.rest = state.timer = null;
    keep();
    draw();
  };
  el('wo-prev').addEventListener('click', () => move(-1));
  el('wo-next').addEventListener('click', () => move(1));
  el('wo-undo').addEventListener('click', () => {
    const last = state.done.pop();
    if (!last) return;
    state.pos = last.i;
    state.rest = state.timer = null;
    keep();
    draw();
    save();
  });
  el('wo-stop').addEventListener('click', () => {
    const open = state.items.some((it, i) => doneFor(i) < it.sets);
    if (open && !confirm('Workout nu afronden?')) return;
    end();
  });

  // ---------- einde ----------
  const drawEnd = () => {
    const rows = state.items.map((it, i) => {
      const sets = state.done.filter(d => d.i === i);
      if (!sets.length) return null;
      const text = sets.map(d => (d.sec ? d.sec + ' s' : d.reps + ' reps') + (d.kg ? ` · ${d.kg} kg` : '')).join(', ');
      return make('div', { className: 'sum' }, make('b', { textContent: it.naam }), make('small', { textContent: text }));
    }).filter(Boolean);
    el('wo-summary').replaceChildren(...rows);
    el('wo-summary').hidden = !rows.length;
    el('wo-end-title').textContent = rows.length ? 'Klaar!' : 'Geen sets gedaan';
    const saved = !saving && !failed;
    el('wo-end-status').textContent = !rows.length ? 'Er is niets opgeslagen.'
      : saving ? 'Opslaan…' : failed ? failed + ' Je sets staan nog op dit apparaat.'
      : `${state.done.length} sets in ${clock(((state.last || state.start) - state.start) / 1000)}, bij je dag gezet.`;
    el('wo-retry').hidden = !failed;
    el('wo-view').hidden = !(saved && result?.id);
    if (result?.id) el('wo-view').href = `/?dag=${result.datum}&bewerk=${result.id}`;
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
  el('wo-new').addEventListener('click', () => {
    if (failed && !confirm('Deze workout is niet opgeslagen. Toch weggooien?')) return;
    forget();
    location.reload();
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
})();
