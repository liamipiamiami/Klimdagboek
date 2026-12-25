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
    const low = Math.min(...vol.map(p => p[0])) - 5, high = Math.max(...vol.map(p => p[1])) + 5;
    const y = v => 105 - (v - low) / (high - low || 1) * 100;
    const nodes = [];
    punten.forEach((p, i) => {
      if (!p) return;
      const x = 6 + i * 260 / Math.max(1, punten.length - 1);
      nodes.push(svg('line', { x1: x, x2: x, y1: y(p[1]), y2: Math.max(y(p[0]), y(p[1]) + 1), class: 'staaf' }));
    });
    if (vol.length && data.gemiddeld) {
      nodes.push(svg('line', { x1: 0, x2: 272, y1: y(data.gemiddeld), y2: y(data.gemiddeld), class: 'gemiddelde' }));
      nodes.push(svg('text', { x: 276, y: y(data.gemiddeld) + 4 }, String(data.gemiddeld)));
    }
    // onderdelen op dezelfde tijdas; het laatste stuk is nog niet gelogd
    const total = Math.max(1, Date.now() - run.start);
    let last = run.start;
    [...(run.marks || []), [null, Date.now()]].forEach(([key, t]) => {
      const x = (last - run.start) / total * 272, w = (t - last) / total * 272;
      last = t;
      if (w < 2) return;
      nodes.push(svg('rect', { x, y: 122, width: w - 2, height: 6, rx: 3, class: key ? 'fase' : 'fase nu' }));
      if (key && w > 40) nodes.push(svg('text', { x: x + 2, y: 144 }, namen[key] || key));
    });
    root.replaceChildren(...nodes);
  };

  const draw = () => {
    const run = read();
    $('#live').hidden = !run;
    if (run) chart(run);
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
  setInterval(tick, 1000);
  addEventListener('pageshow', () => { start = undefined; tick(); });
  tick();
})();
