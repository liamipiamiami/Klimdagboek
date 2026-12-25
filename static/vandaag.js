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
    const y = v => 112 - (v - low) / (high - low || 1) * 104;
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
      nodes.push(svg('path', { d: `${d}L${s[s.length - 1][0]},112L${s[0][0]},112Z`, class: 'vlak' }));
      nodes.push(svg('path', { d, class: 'lijn' }));
    });
    const eind = stukken.flat().pop();
    if (eind) nodes.push(svg('circle', { cx: eind[0], cy: eind[1], r: 4, class: 'nu-punt' }));
    if (vol.length && data.gemiddeld) line(data.gemiddeld, 'gemiddelde');
    const total = Math.max(1, Date.now() - run.start);
    nodes.push(svg('text', { x: 0, y: 126 }, '0:00'));
    nodes.push(svg('text', { x: 268, y: 126, 'text-anchor': 'end' }, `${Math.floor(total / 60000)}:${String(Math.floor(total / 1000) % 60).padStart(2, '0')}`));
    // onderdelen op dezelfde tijdas; het laatste stuk is nog niet gelogd
    let last = run.start;
    [...(run.marks || []), [null, Date.now()]].forEach(([key, t]) => {
      const left = (last - run.start) / total * 268, w = (t - last) / total * 268;
      last = t;
      if (w < 2) return;
      nodes.push(svg('rect', { x: left, y: 134, width: w - 2, height: 5, rx: 2.5, class: key ? 'fase' : 'fase nu' }));
      if (key && w > 44) nodes.push(svg('text', { x: left, y: 149 }, namen[key] || key));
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
