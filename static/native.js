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

  // menubalk onderaan (op elke pagina): de app tekent hem als Liquid Glass, een tik komt hier terug via kdNativeTap
  const isIndex = !!document.querySelector('#sessie');
  const open = () => document.body.classList.contains('open');
  const dd = n => String(n).padStart(2, '0');
  const agendaUrl = () => { const d = new Date(); return `/?maand=${d.getFullYear()}-${dd(d.getMonth() + 1)}`; };
  const vandaagUrl = () => { const d = new Date(); return `/?dag=${d.getFullYear()}-${dd(d.getMonth() + 1)}-${dd(d.getDate())}`; };
  const loopt = () => !!read('kd-sessie-' + user)?.start;
  const klok = ms => {
    const t = Math.max(0, Math.floor(ms / 1000));
    return `${Math.floor(t / 3600)}:${dd(Math.floor(t / 60) % 60)}:${dd(t % 60)}`;
  };
  const acties = {
    werk: () => { location.href = '/workouts'; },
    agenda: () => { location.href = agendaUrl(); },
    plus: () => { const el = document.querySelector('.fab:not(.fab-work):not(.fab-ai)'); el ? el.click() : (location.href = vandaagUrl()); },
    sessie: () => {
      const el = document.querySelector('#sessie');
      if (el) return el.click();
      try { sessionStorage.setItem('kd-open-sessie', '1'); } catch {}
      location.href = agendaUrl();
    },
  };
  try {
    if (sessionStorage.getItem('kd-open-sessie') && document.querySelector('#sessie')) {
      sessionStorage.removeItem('kd-open-sessie');
      setTimeout(() => document.querySelector('#sessie')?.click(), 400);
    }
  } catch {}
  let popupEls = [];
  window.kdNativeTap = id => {
    if (id === 'p:sluit') {
      const pm = document.querySelector('.pmenu');
      if (pm?.open) pm.open = false;
      const pa = document.querySelector('#paneel');
      if (pa && !pa.hidden) pa.click();
      return;
    }
    if (id.startsWith('p:')) { popSig = null; setTimeout(() => { popup(); ui(); }, 60); return popupEls[+id.slice(2)]?.click(); }
    if (id.startsWith('wo-')) { document.getElementById(id)?.click(); return; }
    acties[id]?.();
  };

  // pop-ups (sessiepaneel, profielmenu): de app tekent ze als Liquid Glass; de webversie blijft verborgen klikbaar
  const menuIcoon = t => /account/i.test(t) ? 'person.crop.circle' : /instell/i.test(t) ? 'gearshape'
    : /workout/i.test(t) ? 'dumbbell.fill' : /coach/i.test(t) ? 'sparkles' : /fase/i.test(t) ? 'calendar' : 'circle';
  const popupInfo = () => {
    const pa = document.querySelector('#paneel');
    if (pa && !pa.hidden) {
      popupEls = [...pa.querySelectorAll('.onderdeel'), pa.querySelector('#paneel-annuleer')].filter(Boolean);
      return { plaats: 'onder', titel: pa.querySelector('#paneel-tijden')?.textContent.trim() || 'Sessie',
        items: popupEls.map(el => el.classList.contains('onderdeel')
          ? { label: el.querySelector('span')?.textContent.trim() || '', sub: el.querySelector('small')?.textContent.trim() || '',
              klaar: el.classList.contains('klaar') }
          : { label: el.textContent.trim(), sub: '', gevaar: true }) };
    }
    const pm = document.querySelector('.pmenu');
    if (pm?.open) {
      popupEls = [...pm.querySelectorAll('.pmenu-list a')];
      return { plaats: 'boven', titel: '', items: popupEls.map(el => ({ label: el.textContent.trim(), sub: '', icoon: menuIcoon(el.textContent) })) };
    }
    popupEls = [];
    return null;
  };
  let popSig = null;
  const popup = () => {
    const p = popupInfo(), sig = JSON.stringify(p);
    if (sig === popSig) return;
    popSig = sig;
    bridge.postMessage({ kind: 'popup', popup: p });
  };
  let uiSig = null;
  const ui = () => {
    const agenda = isIndex && !open(), run = read('kd-sessie-' + user);
    const live = location.pathname.startsWith('/workouts') && !!read('kd-live-' + user)?.items?.length
      && !document.querySelector('#wo-live')?.hidden && !document.querySelector('#wo-end:not([hidden])');
    // Tijdens een actieve workout wordt de navigatie direct de workoutbediening.
    const knoppen = live ? [
      { id: 'wo-back', icoon: 'backward.end.fill', label: 'Vorige', actief: false,
        uitgeschakeld: !!document.querySelector('#wo-back')?.disabled },
      { id: 'wo-play', icoon: document.querySelector('#wo-live')?.classList.contains('paused') ? 'play.fill' : 'pause.fill',
        label: document.querySelector('#wo-live')?.classList.contains('paused') ? 'Hervat' : 'Pauze', actief: false },
      { id: 'wo-fwd', icoon: 'forward.end.fill', label: 'Volgende', actief: false,
        uitgeschakeld: !!document.querySelector('#wo-fwd')?.disabled },
    ] : [
      { id: 'werk', icoon: 'dumbbell.fill', label: 'Workouts', actief: location.pathname.startsWith('/workouts') },
      { id: 'agenda', icoon: 'calendar', label: 'Agenda', actief: agenda },
      { id: 'plus', icoon: 'plus', label: 'Nieuw', actief: isIndex && open() },
    ];
    const timer = agenda ? (run?.start ? klok(Date.now() - run.start) : 'Start sessie') : '';
    document.documentElement.classList.toggle('native-workout', !!live);
    const sig = JSON.stringify([knoppen, timer]);
    if (sig === uiSig) return;
    uiSig = sig;
    bridge.postMessage({ kind: 'ui', knoppen, timer });
  };

  // meteen bijwerken als een menu of paneel opent of sluit, niet pas bij de volgende seconde
  new MutationObserver(() => { popup(); ui(); }).observe(document.documentElement,
    { subtree: true, attributes: true, attributeFilter: ['hidden', 'open', 'class'] });

  const alles = () => { sessie(); workout(); ui(); popup(); };
  // localStorage wordt door de workout- en sessiecode op dezelfde pagina bijgewerkt;
  // onderschep die writes zodat native UI en Live Activities meteen synchroniseren.
  const nativeSet = Storage.prototype.setItem, nativeRemove = Storage.prototype.removeItem;
  Storage.prototype.setItem = function(key, value) {
    nativeSet.call(this, key, value);
    if (this === localStorage && (key === 'kd-live-' + user || key === 'kd-sessie-' + user)) queueMicrotask(alles);
  };
  Storage.prototype.removeItem = function(key) {
    nativeRemove.call(this, key);
    if (this === localStorage && (key === 'kd-live-' + user || key === 'kd-sessie-' + user)) queueMicrotask(alles);
  };
  // Alleen de zichtbare sessieklok hoeft nog per seconde ververst te worden.
  setInterval(ui, 1000);
  addEventListener('storage', alles);
  addEventListener('pageshow', alles);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) alles(); });
  alles();
})();
