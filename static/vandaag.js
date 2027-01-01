// pagina Vandaag: hartslag van de band (via de iPhone-app, Bluetooth) en de onderdelen van de lopende sessie
(() => {
  const $ = s => document.querySelector(s);
  const button = $('#sessie');
  const form = $('#log'), melding = $('#bewaard');
  if (!form && !button) return;

  const KEY = 'kd-sessie-' + button?.dataset.user;
  const bridge = window.webkit?.messageHandlers?.kd;
  const read = () => { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } };
  const send = (actie, extra = {}) => bridge?.postMessage({ kind: 'hartslag', actie, ...extra });
  let data = { status: 'uit', punten: [], apparaten: [] };

  // de vakken van de app omgezet naar tijd:bpm, om bij het stoppen te bewaren
  window.kdMetingen = run => (data.punten || []).flatMap((p, i, all) =>
    p ? [`${Math.round(run.start + (i + .5) / all.length * (Date.now() - run.start))}:${Math.round((p[0] + p[1]) / 2)}`] : []).join(',');

  // live hartslag: eenvoudige lijn links, het getal rechts
  const live = run => {
    const vak = $('#live');
    vak.hidden = !run;
    if (!run) return;
    const punten = data.punten || [], waarden = punten.filter(Boolean).map(p => (p[0] + p[1]) / 2);
    $('#live-bpm').textContent = data.bpm || '–';
    const laag = Math.min(...waarden) - 5, hoog = Math.max(...waarden) + 5;
    const stukken = [];
    let stuk = '';
    punten.forEach((p, i) => {
      if (!p) { if (stuk) { stukken.push(stuk); stuk = ''; } return; }
      const x = ((i + .5) / punten.length * 220).toFixed(1);
      const y = (4 + (hoog - (p[0] + p[1]) / 2) / (hoog - laag) * 62).toFixed(1);
      stuk += `${stuk ? 'L' : 'M'}${x},${y}`;
    });
    if (stuk) stukken.push(stuk);
    const lijn = stukken.join('');
    const vlak = stukken.filter(s => s.includes('L')).map(s => {
      const xs = [...s.matchAll(/[ML]([\d.]+),/g)].map(m => m[1]);
      return `${s} L${xs[xs.length - 1]},70 L${xs[0]},70 Z`;
    }).join('');
    $('#live-graf').innerHTML = lijn ? `<path class="vlak" d="${vlak}"/><path class="hr-lijn" d="${lijn}"/>`
      : `<text x="110" y="38" text-anchor="middle">${bridge ? 'Wachten op de hartslagband…' : 'Alleen in de iPhone-app'}</text>`;
  };

  const draw = () => {
    if (!button) return;
    const run = read();
    if ($('#verloop')) $('#verloop').hidden = !!run;
    const uit = $('#uit');
    if (uit) uit.hidden = !run;
    live(run);
    fasen(run);
  };

  // balk onder de hartslag + gelogde fasen schuiven naar boven
  let volgorde = '';
  const fasen = run => {
    const lijst = $('#paneel-lijst'), balk = $('#fase-balk');
    if (!lijst || !balk) return;
    const rijen = [...lijst.children], marks = run?.marks || [];
    rijen.forEach((r, i) => { r.dataset.nr ??= i; r.classList.add('fk' + r.dataset.nr % 6); });
    let van = run?.start;
    balk.innerHTML = marks.map(([k, t]) => {
      const nr = rijen.find(r => r.dataset.key === k)?.dataset.nr;
      const schaal = 220 / Math.max(1, Date.now() - run.start);
      const uit = nr === undefined ? '' : `<rect class="fk${nr % 6}" x="${(van - run.start) * schaal}" width="${(t - van) * schaal}" height="8"/>`;
      van = t;
      return uit;
    }).join('');
    const eerst = [...new Set(marks.map(m => m[0]).filter(Boolean))];
    if (eerst.join() === volgorde) return;
    volgorde = eerst.join();
    const oud = new Map(rijen.map(r => [r, r.getBoundingClientRect().top]));
    const plek = r => (eerst.indexOf(r.dataset.key) + 1) || 100 + +r.dataset.nr;
    rijen.sort((a, b) => plek(a) - plek(b)).forEach(r => lijst.append(r));
    if (!matchMedia('(prefers-reduced-motion: reduce)').matches) rijen.forEach(r =>
      r.animate([{ transform: `translateY(${oud.get(r) - r.getBoundingClientRect().top}px)` }, { transform: 'none' }], { duration: 450, easing: 'ease-out' }));
  };
  $('#paneel-lijst')?.addEventListener('click', () => setTimeout(draw));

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
  if (form) {
  form.addEventListener('input', wijzig);
  form.addEventListener('change', wijzig);
  form.addEventListener('click', e => { if (e.target.closest('.weg')) wijzig(); });
  form.addEventListener('submit', e => { e.preventDefault(); bewaar(); });
  addEventListener('pagehide', bewaar);
  window.kdBewaar = bewaar;
  }
  if (!button) return;
  setInterval(tick, 1000);
  addEventListener('pageshow', () => { start = undefined; tick(); });
  tick();
})();
