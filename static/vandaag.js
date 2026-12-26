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

  const max = Number($('#live').dataset.max) || 190;
  const zone = v => [.5, .6, .7, .8, .9].filter(z => v >= z * max).length;
  // de vakken van de app omgezet naar [tijd, bpm]
  const metingen = run => (data.punten || []).flatMap((p, i, all) =>
    p ? [[Math.round(run.start + (i + .5) / all.length * (Date.now() - run.start)), Math.round((p[0] + p[1]) / 2)]] : []);
  window.kdMetingen = run => metingen(run).map(m => m.join(':')).join(',');

  const chart = run => {
    const total = Math.max(60000, Date.now() - run.start), x = t => (t - run.start) / total * 292;
    const hr = metingen(run), nodes = [];
    let vorige = run.start;
    [...(run.marks || []), ['', Date.now()]].forEach(([key, t], i) => {
      nodes.push(svg('rect', { x: x(vorige), y: 4, width: Math.max(0, x(t) - x(vorige)), height: 112, class: key ? `band b${i % 6}` : 'band open' }));
      if (key) nodes.push(svg('text', { x: x(vorige) + 3, y: 14 }, namen[key] || key));
      vorige = t;
    });
    if (hr.length) {
      const low = Math.min(...hr.map(m => m[1])) - 5, high = Math.max(...hr.map(m => m[1])) + 5;
      const y = v => 20 + (high - v) / (high - low) * 96;
      nodes.push(svg('path', { class: 'hr-lijn', d: hr.map(([t, v], i) => `${i ? 'L' : 'M'}${x(t)},${y(v)}`).join('') }));
      nodes.push(svg('text', { x: 320, y: 28, 'text-anchor': 'end' }, String(high)), svg('text', { x: 320, y: 116, 'text-anchor': 'end' }, String(low)));
    }
    nodes.push(svg('text', { x: 0, y: 132 }, '0:00'), svg('text', { x: 292, y: 132, 'text-anchor': 'end' }, `${Math.floor(total / 60000)} min`));
    $('#grafiek').replaceChildren(...nodes);
  };

  const draw = () => {
    const run = read();
    $('#live').hidden = !run;
    $('#bewaard-verloop').hidden = !!run;
    if (run) chart(run);
    $('#sessie-status').textContent = run ? 'Sessie bezig' : 'Klaar om te starten';
    $('#verstreken').hidden = !run;
    const mark = run?.marks?.[run.marks.length - 1];
    $('#onderdeel-nu').textContent = mark ? namen[mark[0]] || mark[0] : '';
    $('#bpm').textContent = data.bpm || '–';
    $('#zone-nu').textContent = data.bpm ? (zone(data.bpm) ? `zone ${zone(data.bpm)}` : 'rust') : '';
  };

  const tabs = document.querySelectorAll('.logtabs button');
  const kies = nr => {
    tabs.forEach(t => { t.classList.toggle('on', t.dataset.tab === nr); t.setAttribute('aria-pressed', t.dataset.tab === nr); });
    document.querySelectorAll('#log section[data-page]').forEach(p => { p.hidden = p.dataset.page !== nr; });
  };
  tabs.forEach(t => t.addEventListener('click', () => kies(t.dataset.tab)));
  kies('1');

  window.kdHartslag = d => { data = d; draw(); };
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
