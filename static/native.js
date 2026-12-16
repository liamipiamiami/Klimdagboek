// brug naar de iPhone-app: stuurt de lopende sessie en workout door naar Live Activities.
// In een gewone browser (zonder de app) doet dit bestand niets.
(() => {
  const bridge = window.webkit?.messageHandlers?.kd;
  const user = document.querySelector('meta[name=kd-user]')?.content;
  if (!bridge || !user) return;
  const stilleBron = document.currentScript?.src ? new URL('stil.wav', document.currentScript.src).href : '/static/stil.wav';
  const read = key => { try { return JSON.parse(localStorage.getItem(key)); } catch { return null; } };
  const sent = {};
  document.documentElement.classList.add('native');  // de knoppen onderaan zijn dan native (zie ios/App/GlasBalk.swift)
  const post = (kind, body) => {
    const sig = body ? JSON.stringify(body) : '';
    if (sent[kind] === sig) return;  // alleen versturen als er iets veranderd is
    sent[kind] = sig;
    bridge.postMessage(body ? { kind, action: 'sync', ...body } : { kind, action: 'end' });
  };

  // een stil geluid houdt de pagina actief als de telefoon op slot zit, zodat de workout doortelt
  let stil = null;
  const wakker = aan => {
    if (!aan) return stil?.pause();
    if (!stil) { stil = new Audio(stilleBron); stil.loop = true; stil.volume = 0.01; }
    if (stil.paused) stil.play().catch(() => {});
  };

  const sessie = () => {
    const run = read('kd-sessie-' + user);
    if (!run?.start) return post('sessie', null);
    post('sessie', { titel: 'Klimsessie', ondertitel: 'Sessie loopt', fase: 'sessie', modus: 'op',
      start: run.start, einde: run.start, gepauzeerd: false, seconden: 0 });
  };

  const workout = () => {
    const st = read('kd-live-' + user);
    const nu = Date.now();
    const klaar = () => { wakker(false); return post('workout', null); };
    if (!st?.items?.length || !Array.isArray(st.done)) return klaar();
    const gedaan = i => st.done.filter(d => d.i === i).length;
    if (st.items.every((it, i) => gedaan(i) >= it.sets)) return klaar();
    if (nu - (st.last || st.start) > 3 * 3600e3) return klaar();
    const it = st.items[st.pos];
    if (!it) return klaar();
    const n = Math.min(gedaan(st.pos), it.sets - 1);
    const val = key => it.perSet?.[n]?.[key] ?? it[key];
    const eenheid = it.modus === 'tijd' ? 'sec' : 'reps';
    const kg = val('kg') ? ` · ${val('kg')} kg` : '';
    const stap = st.items.length > 1 ? `${st.pos + 1}/${st.items.length} · ` : '';
    const set = `${stap}set ${n + 1} van ${it.sets}`;
    const pauze = st.paused || 0;
    const rest = secs => Math.max(0, Math.round(secs));
    let body;
    if (st.rest) {
      const einde = st.rest.until;
      if (!pauze && einde < nu - 120000) return klaar();  // niemand heeft de workout verder gezet
      body = { titel: 'Rust', ondertitel: `Straks: ${it.naam}, ${set}`, fase: 'rust', modus: 'af',
        start: einde - st.rest.total * 1000, einde, gepauzeerd: !!pauze, seconden: pauze ? rest((einde - pauze) / 1000) : 0 };
    } else if (it.modus === 'tijd' && st.timer) {
      const { go, doel } = st.timer;
      const einde = go + doel * 1000;
      if (!pauze && einde < nu - 120000) return klaar();
      const voorbereiding = go > (pauze || nu);
      body = voorbereiding
        ? { titel: it.naam, ondertitel: `Klaar maken · ${set}`, fase: 'klaar', modus: 'af', start: go - 5000, einde: go,
            gepauzeerd: !!pauze, seconden: pauze ? rest((go - pauze) / 1000) : 0 }
        : { titel: it.naam, ondertitel: `${set}${kg}`, fase: 'set', modus: 'af', start: go, einde,
            gepauzeerd: !!pauze, seconden: pauze ? rest((einde - pauze) / 1000) : 0 };
    } else if (it.modus === 'tijd') {
      body = { titel: it.naam, ondertitel: `${set} · ${val('doel')} ${eenheid}${kg}`, fase: 'klaar', modus: 'geen',
        start: nu, einde: nu, gepauzeerd: false, seconden: 0 };
    } else {
      body = { titel: it.naam, ondertitel: `${set} · ${val('doel')} ${eenheid}${kg}`, fase: 'set', modus: 'op',
        start: st.start, einde: st.start, gepauzeerd: !!pauze, seconden: pauze ? rest((pauze - st.start) / 1000) : 0 };
    }
    wakker(!pauze);
    post('workout', body);
  };

  // knoppen onderaan: de app tekent ze als echt Liquid Glass, een tik klikt hier op de verborgen webknop
  const knopDefs = [
    { id: 'ai', sel: '.fab-ai', icoon: () => 'sparkles', label: () => 'AI' },
    { id: 'werk', sel: '.fab-work', icoon: () => 'dumbbell.fill', label: () => '' },
    { id: 'sessie', sel: '#sessie', icoon: el => (el.classList.contains('aan') ? 'timer' : 'play.fill'),
      label: el => el.querySelector('span')?.textContent.trim() || '', actief: el => el.classList.contains('aan') },
    { id: 'plus', sel: '.fab:not(.fab-work):not(.fab-ai)', icoon: () => 'plus', label: () => '' },
  ];
  const zichtbaar = el => el && el.getClientRects().length > 0;
  window.kdNativeTap = id => {
    const d = knopDefs.find(x => x.id === id);
    const el = d && document.querySelector(d.sel);
    if (el) el.click();
  };
  let uiSig = null;
  const ui = () => {
    const knoppen = [];
    for (const d of knopDefs) {
      const el = document.querySelector(d.sel);
      if (!zichtbaar(el)) continue;
      knoppen.push({ id: d.id, icoon: d.icoon(el), label: d.label(el), actief: !!(d.actief && d.actief(el)) });
    }
    const sig = JSON.stringify(knoppen);
    if (sig === uiSig) return;
    uiSig = sig;
    bridge.postMessage({ kind: 'ui', knoppen });
  };

  const alles = () => { sessie(); workout(); ui(); };
  setInterval(alles, 1000);
  addEventListener('storage', alles);
  addEventListener('pageshow', alles);
  alles();
})();
