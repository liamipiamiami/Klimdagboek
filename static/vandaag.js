// pagina Vandaag: hartslag van de band (via de iPhone-app, Bluetooth) en de onderdelen van de lopende sessie
(() => {
  const $ = s => document.querySelector(s);
  const button = $('#sessie');
  const form = $('#log'), melding = $('#bewaard');
  if (!form) return;

  // hartslaglijn aan of uit, per grafiek onthouden
  document.querySelectorAll('[data-hr]').forEach(vink => {
    const sleutel = 'kd-hr-' + vink.dataset.hr, vak = vink.closest('.kaartje, #verloop');
    const zet = () => vak.classList.toggle('zonder-hr', !vink.checked);
    try { vink.checked = localStorage.getItem(sleutel) !== 'uit'; } catch {}
    vink.addEventListener('change', () => { zet(); try { localStorage.setItem(sleutel, vink.checked ? 'aan' : 'uit'); } catch {} });
    zet();
  });
  // grotere grafieken: schuif door de tijd
  const klok = t => new Date(t * 1000).toLocaleTimeString('nl-NL', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Amsterdam' });
  document.querySelectorAll('svg[data-graf]').forEach(svg => {
    const g = JSON.parse(svg.dataset.graf);
    const lijn = document.createElementNS('http://www.w3.org/2000/svg', 'line');
    lijn.setAttribute('class', 'cursor'); lijn.setAttribute('y1', 4); lijn.setAttribute('y2', g.h);
    svg.append(lijn);
    const schuif = Object.assign(document.createElement('input'), { type: 'range', min: 0, max: 1000, value: 0, className: 'graf-schuif' });
    schuif.setAttribute('aria-label', 'Tijd in de grafiek');
    const uit = Object.assign(document.createElement('p'), { className: 'graf-uit' });
    const balken = svg.querySelectorAll('rect.fase');
    let vorigDeel;
    const zet = () => {
      const t = g.van + (g.tot - g.van) * schuif.value / 1000, x = g.x + g.w * schuif.value / 1000;
      lijn.setAttribute('x1', x); lijn.setAttribute('x2', x);
      const nr = g.delen.findIndex(([a, b]) => t >= a && t <= b), deel = g.delen[nr];
      balken.forEach((r, i) => r.classList.toggle('uit', nr >= 0 && i !== nr));
      if (vorigDeel !== undefined && vorigDeel !== nr) window.kdHaptic?.('keuze');
      vorigDeel = nr;
      const dichtst = g.hr.reduce((m, p) => !m || Math.abs(p[0] - t) < Math.abs(m[0] - t) ? p : m, null);
      const hart = dichtst && Math.abs(dichtst[0] - t) <= 600 && !svg.closest('.zonder-hr') ? `${dichtst[1]} bpm` : '';
      uit.textContent = [klok(t), deel?.[2], hart].filter(Boolean).join(' · ');
    };
    schuif.addEventListener('input', zet);
    svg.after(schuif, uit);
    zet();
  });
  const KEY = 'kd-sessie-' + button?.dataset.user;
  const bridge = window.webkit?.messageHandlers?.kd;
  const read = () => { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } };
  const send = (actie, extra = {}) => bridge?.postMessage({ kind: 'hartslag', actie, ...extra });
  let data = { status: 'uit', punten: [], apparaten: [] };

  // de vakken van de app omgezet naar tijd:bpm, om bij het stoppen te bewaren
  window.kdMetingen = run => (data.punten || []).flatMap((p, i, all) =>
    p ? [`${Math.round(run.start + (i + .5) / all.length * (Date.now() - run.start))}:${Math.round((p[0] + p[1]) / 2)}`] : []).join(',');

  // live hartslag zoals in de Live Activity, met daaronder de balk met onderdelen
  const live = run => {
    const vak = $('#live');
    vak.hidden = !run;
    if (!run) return;
    const punten = data.punten || [], waarden = punten.filter(Boolean).map(p => (p[0] + p[1]) / 2);
    $('#live-bpm').textContent = data.bpm || '–';
    const laag = Math.min(...waarden) - 5, hoog = Math.max(...waarden) + 5;
    let d = '', gat = true;
    punten.forEach((p, i) => {
      if (!p) { gat = true; return; }
      d += `${gat ? 'M' : 'L'}${((i + .5) / punten.length * 292).toFixed(1)},${(6 + (hoog - (p[0] + p[1]) / 2) / (hoog - laag) * 84).toFixed(1)}`;
      gat = false;
    });
    const nu = Date.now(), duur = Math.max(nu - run.start, 60000), x = t => (t - run.start) / duur * 320;
    let vorige = run.start;
    const delen = (run.marks || []).map(([key, t], i) => {
      const a = vorige, w = x(t) - x(a);
      vorige = t;
      const naam = document.querySelector(`#paneel-lijst [data-key="${CSS.escape(key)}"] span`)?.textContent || key;
      return `<rect class="b${i % 6}" x="${x(a)}" y="100" width="${Math.max(1, w - 2)}" height="22" rx="5"/>`
        + `<text class="fasenaam" x="${x(a) + w / 2}" y="115" text-anchor="middle">${w > naam.length * 6 ? naam.replace(/[<&]/g, '') : i + 1}</text>`;
    }).join('');
    const rest = 320 - x(vorige);
    $('#live-graf').innerHTML = (d ? `<path class="hr-lijn" d="${d}"/><text x="320" y="12" text-anchor="end">${Math.round(hoog)}</text><text x="320" y="90" text-anchor="end">${Math.round(laag)}</text>`
      : `<text x="160" y="52" text-anchor="middle">${bridge ? 'Wachten op de hartslagband…' : 'Live hartslag werkt in de iPhone-app'}</text>`)
      + delen + `<rect class="fase-nu" x="${x(vorige)}" y="100" width="${Math.max(0, rest)}" height="22" rx="5"/>`
      + (rest > 30 ? `<text x="${x(vorige) + rest / 2}" y="115" text-anchor="middle">nu</text>` : '');
  };

  const draw = () => {
    if (!button) return;
    const run = read();
    if ($('#verloop')) $('#verloop').hidden = !!run;
    live(run);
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
  if (!button) return;
  setInterval(tick, 1000);
  addEventListener('pageshow', () => { start = undefined; tick(); });
  tick();
})();
