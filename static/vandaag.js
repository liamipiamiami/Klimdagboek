// pagina Vandaag: hartslag van de band (via de iPhone-app, Bluetooth) en de onderdelen van de lopende sessie
(() => {
  const $ = s => document.querySelector(s);
  const button = $('#sessie');
  if (!button) return;
  const KEY = 'kd-sessie-' + button.dataset.user;
  const bridge = window.webkit?.messageHandlers?.kd;
  const read = () => { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } };
  const namen = {};
  document.querySelectorAll('#paneel .onderdeel').forEach(el => { namen[el.dataset.key] = el.querySelector('span').textContent.trim(); });
  const send = (actie, extra = {}) => bridge?.postMessage({ kind: 'hartslag', actie, ...extra });
  let data = { status: 'uit', punten: [], apparaten: [] };

  const svg = (tag, attrs, text) => {
    const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
    Object.entries(attrs).forEach(([k, v]) => el.setAttribute(k, v));
    if (text) el.textContent = text;
    return el;
  };

  const chart = run => {
    const root = $('#grafiek');
    const punten = data.punten || [];
    const vol = punten.filter(Boolean);
    const low = vol.length ? Math.floor((Math.min(...vol.map(p => p[0])) - 5) / 10) * 10 : 60;
    const high = vol.length ? Math.ceil((Math.max(...vol.map(p => p[1])) + 5) / 10) * 10 : 180;
    const y = v => 96 - (v - low) / (high - low || 1) * 88;
    const x = i => i * 268 / Math.max(1, punten.length - 1);
    const nodes = [];
    const line = (v, cls, label) => {
      nodes.push(svg('line', { x1: 0, x2: 268, y1: y(v), y2: y(v), class: cls }));
      nodes.push(svg('text', { x: 300, y: y(v) + 3, class: cls, 'text-anchor': 'end' }, String(Math.round(v))));
    };
    [low, high].forEach(v => line(v, 'raster'));
    // vloeiende lijn; bij een gat in de meting begint een nieuw stuk
    const stukken = [[]];
    punten.forEach((p, i) => p ? stukken[stukken.length - 1].push([x(i), y((p[0] + p[1]) / 2)]) : stukken.push([]));
    stukken.filter(s => s.length).forEach(s => {
      let d = `M${s[0]}`;
      for (let i = 1; i < s.length; i++) {
        const m = (s[i - 1][0] + s[i][0]) / 2;
        d += `C${m},${s[i - 1][1]} ${m},${s[i][1]} ${s[i]}`;
      }
      nodes.push(svg('path', { d: `${d}L${s[s.length - 1][0]},96L${s[0][0]},96Z`, class: 'vlak' }));
      nodes.push(svg('path', { d, class: 'lijn' }));
    });
    const eind = stukken.flat().pop();
    if (eind) nodes.push(svg('circle', { cx: eind[0], cy: eind[1], r: 4, class: 'nu-punt' }));
    if (vol.length && data.gemiddeld) line(data.gemiddeld, 'gemiddelde');
    const total = Math.max(1, Date.now() - run.start);
    nodes.push(svg('text', { x: 0, y: 116 }, '0:00'));
    nodes.push(svg('text', { x: 268, y: 116, 'text-anchor': 'end' }, `${Math.floor(total / 60000)}:${String(Math.floor(total / 1000) % 60).padStart(2, '0')}`));
    root.replaceChildren(...nodes);
  };

  const draw = () => {
    const run = read();
    $('#live').hidden = !run;
    if (run) chart(run);
    $('#sessie-status').textContent = run ? 'Sessie bezig' : 'Klaar om te starten';
    $('#verstreken').hidden = !run;
    const mark = run?.marks?.[run.marks.length - 1];
    $('#onderdeel-nu').textContent = mark ? namen[mark[0]] || mark[0] : '';
    $('#live-badge').hidden = !data.bpm;
    $('#bpm').textContent = data.bpm || '–';
    $('#band').hidden = !bridge;
    if (!bridge) return;
    const teksten = { uit: 'Geen hartslagband gekozen.', zoeken: 'Zoeken… zet in Google Health "Hartslag delen" aan.',
      verbinden: 'Verbinden…', verbonden: `${data.naam || 'Band'} verbonden${!run && data.bpm ? ` · ${data.bpm} bpm` : ''}`,
      geenbluetooth: 'Zet Bluetooth aan en geef de app toestemming.' };
    $('#band-status').textContent = teksten[data.status] || '';
    $('#band-knop').textContent = data.status === 'uit' || data.status === 'geenbluetooth' ? 'Fitbit Air verbinden'
      : data.status === 'zoeken' ? 'Stop zoeken' : 'Ontkoppel';
    const lijst = data.status === 'zoeken' ? data.apparaten || [] : [];
    const sig = JSON.stringify(lijst);
    if ($('#band-lijst').dataset.sig === sig) return;
    $('#band-lijst').dataset.sig = sig;
    $('#band-lijst').replaceChildren(...lijst.map(a => {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'onderdeel';
      b.textContent = a.naam;
      b.addEventListener('click', () => send('kies', { id: a.id }));
      return b;
    }));
  };

  const tabs = document.querySelectorAll('.logtabs button');
  const kies = nr => {
    tabs.forEach(t => { t.classList.toggle('on', t.dataset.tab === nr); t.setAttribute('aria-pressed', t.dataset.tab === nr); });
    document.querySelectorAll('#log section[data-page]').forEach(p => { p.hidden = p.dataset.page !== nr; });
  };
  tabs.forEach(t => t.addEventListener('click', () => kies(t.dataset.tab)));
  kies('1');

  window.kdHartslag = d => { data = d; draw(); };
  $('#band-knop').addEventListener('click', () => {
    send(data.status === 'uit' || data.status === 'geenbluetooth' ? 'zoek' : data.status === 'zoeken' ? 'stop' : 'wis');
  });
  let start;
  const tick = () => {
    const now = read()?.start || 0;
    if (now !== start) { start = now; send('sessie', { start }); }
    draw();
  };
  // logboek: vanzelf opslaan, kort na de laatste wijziging
  const form = $('#log'), melding = $('#bewaard');
  let timer, vuil = false, bezig = Promise.resolve();
  const bewaar = () => {
    clearTimeout(timer);
    return bezig = bezig.then(async () => {
      if (!vuil) return;
      vuil = false;
      try {
        const res = await fetch(form.action, { method: 'POST', body: new FormData(form), keepalive: true });
        if (!res.ok || res.redirected) throw new Error(res.status === 400 ? 'Controleer je invoer' : 'Niet opgeslagen');
        form.elements.id.value = (await res.json()).id;
        melding.textContent = 'Opgeslagen';
      } catch (e) { vuil = true; melding.textContent = e.message || 'Niet opgeslagen'; }
    });
  };
  const wijzig = () => { vuil = true; clearTimeout(timer); timer = setTimeout(bewaar, 800); };
  form.addEventListener('input', wijzig);
  form.addEventListener('change', wijzig);
  form.addEventListener('click', e => { if (e.target.closest('.weg')) wijzig(); });
  form.addEventListener('submit', e => { e.preventDefault(); bewaar(); });
  addEventListener('pagehide', bewaar);
  window.kdBewaar = bewaar;
  setInterval(tick, 1000);
  addEventListener('pageshow', () => { start = undefined; tick(); });
  tick();
})();
