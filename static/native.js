// brug naar de iPhone-app: de knoppen onderaan en de pop-ups tekent de app als Liquid Glass (en de Live Activity van de sessietimer).
// In een gewone browser (zonder de app) doet dit bestand niets.
(() => {
  const bridge = window.webkit?.messageHandlers?.kd;
  const user = document.querySelector('meta[name=kd-user]')?.content;
  if (!bridge || !user) return;
  const read = key => { try { return JSON.parse(localStorage.getItem(key)); } catch { return null; } };
  // trillingen: de app maakt ze (kind 'haptic'); alleen bij echte tikken van de gebruiker
  let laatsteTril = 0;
  window.kdHaptic = soort => {
    if (Date.now() - laatsteTril < 60) return;
    laatsteTril = Date.now();
    bridge.postMessage({ kind: 'haptic', soort });
  };
  document.addEventListener('click', e => {
    if (!e.isTrusted) return;
    const el = e.target.closest('button, a.button, a.naar-dag, summary, .day, input[type=checkbox], input[type=radio]');
    if (!el || el.disabled) return;
    window.kdHaptic(el.matches('#sessie') ? 'zwaar' : el.matches('#sessie-stop, #paneel-annuleer, .remove, .weg') ? 'waarschuwing'
      : el.matches('.onderdeel') ? 'succes' : el.matches('input, summary, .day, .logtabs button') ? 'keuze' : 'licht');
  }, true);
  document.addEventListener('input', e => { if (e.isTrusted && e.target.matches('input[type=range]:not(.graf-schuif)')) window.kdHaptic('keuze'); }, true);
  document.addEventListener('change', e => { if (e.isTrusted && e.target.matches('select')) window.kdHaptic('keuze'); }, true);
  document.documentElement.classList.add('native');  // de knoppen onderaan zijn dan native (zie ios/App/GlasBalk.swift)

  // Live Activity alleen voor de sessietimer: de klok telt zelf door, eronder staan de minuten per onderdeel
  // de namen staan alleen op de agenda; onthoud ze voor andere pagina's
  const namen = read('kd-namen') || {};
  const gezien = document.querySelectorAll('#onderdelen .onderdeel');
  if (gezien.length) {
    gezien.forEach(el => { namen[el.dataset.key] = el.querySelector('span')?.textContent.trim() || el.dataset.key; });
    try { localStorage.setItem('kd-keuzes', JSON.stringify([...gezien].map(el => el.dataset.key))); } catch {}
    try { localStorage.setItem('kd-namen', JSON.stringify(namen)); } catch {}
  }
  let sessieSig = null;
  const sessie = () => {
    const run = read('kd-sessie-' + user);
    let body = null;
    if (run?.start) {
      const totaal = {};
      let laatst = run.start;
      (run.marks || []).forEach(([key, t]) => { if (key) totaal[key] = (totaal[key] || 0) + (t - laatst) / 60000; laatst = t; });
      const regel = Object.entries(totaal).map(([k, m]) => `${namen[k] || k} ${Math.max(1, Math.round(m))} min`).join(' · ');
      body = { titel: 'Klimsessie', ondertitel: regel || 'Sessie loopt', fase: 'sessie', modus: 'op',
        start: run.start, einde: run.start, gepauzeerd: false, seconden: 0, sinds: laatst,
        keuzes: (read('kd-keuzes') || []).map(k => ({ sleutel: k, naam: namen[k] || k, minuten: totaal[k] ? Math.max(1, Math.round(totaal[k])) : 0 })) };
    }
    const sig = JSON.stringify(body);
    if (sig === sessieSig) return;
    sessieSig = sig;
    bridge.postMessage(body ? { kind: 'sessie', action: 'sync', ...body } : { kind: 'sessie', action: 'end' });
  };

  // onderdelen die in de Live Activity zijn aangetikt
  window.kdMerken = nieuw => {
    const run = read('kd-sessie-' + user);
    if (run?.start) {
      const marks = run.marks || [];
      nieuw.forEach(([key, t]) => { if (t > run.start && !marks.some(m => m[1] === t)) marks.push([key, t]); });
      run.marks = marks.sort((a, b) => a[1] - b[1]);
      localStorage.setItem('kd-sessie-' + user, JSON.stringify(run));
    }
    return true;
  };

  // menubalk onderaan (op elke pagina): de app tekent hem als Liquid Glass, een tik komt hier terug via kdNativeTap
  const isIndex = !!document.querySelector('#agenda');
  const open = () => document.body.classList.contains('open');
  const dd = n => String(n).padStart(2, '0');
  const agendaUrl = () => { const d = new Date(); return `/?maand=${d.getFullYear()}-${dd(d.getMonth() + 1)}`; };
  const acties = {
    vandaag: () => { location.href = '/vandaag'; },
    // al op de agenda: alleen naar vandaag, niet de hele pagina opnieuw laden
    agenda: () => {
      const vandaag = document.querySelector('#to-today');
      if (vandaag && !open()) vandaag.click(); else location.href = agendaUrl();
    },
    gezondheid: () => { location.href = '/gezondheid'; },
    account: () => { location.href = '/instellingen'; },
    coach: () => { const url = document.querySelector('.data-knop')?.dataset.coach; if (url) location.href = url; },
  };
  let popupEls = [];
  let topEls = [];
  window.kdNativeTap = id => {
    if (id === 'p:sluit') {
      const pm = document.querySelector('.pmenu');
      if (pm?.open) pm.open = false;
      return;
    }
    if (id.startsWith('top:')) {
      // opnieuw zoeken: cached nodes raken soms stale na navigatie/DOM-update
      const balk = document.querySelector('.glasbalk');
      const els = balk ? [...balk.querySelectorAll('a.glasknop, button.glasknop')] : topEls;
      const el = els[+id.slice(4)];
      if (!el) return;
      if (el.tagName === 'A' && el.href) {
        location.href = el.href;
        return;
      }
      // button (verwijderen e.d.): native click + event
      el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, view: window }));
      return;
    }
    const g = document.querySelector(`[data-glas="${id}"]`);
    if (g) {
      if (g.tagName === 'A' && g.href) location.href = g.href; else g.click();
      return;
    }
    if (id.startsWith('p:')) { popSig = null; setTimeout(() => { popup(); ui(); }, 60); return popupEls[+id.slice(2)]?.click(); }
    if (id.startsWith('wo-')) { document.getElementById(id)?.click(); return; }
    acties[id]?.();
  };

  // Alleen het profielmenu wordt native getekend; de timerlijst blijft onderdeel van de gewone pagina.
  const menuIcoon = t => /account/i.test(t) ? 'person.crop.circle' : /instell/i.test(t) ? 'gearshape'
    : /workout/i.test(t) ? 'dumbbell.fill' : /coach/i.test(t) ? 'sparkles' : /fase/i.test(t) ? 'calendar' : 'circle';
  const popupInfo = () => {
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
    const agenda = isIndex;
    const live = location.pathname.startsWith('/workouts') && !!read('kd-live-' + user)?.items?.length
      && !document.querySelector('#wo-live')?.hidden && !document.querySelector('#wo-end:not([hidden])');
    // Tijdens een actieve workout wordt de navigatie direct de workoutbediening.
    const modaal = !!document.querySelector('.kies-laag');  // keuzeblad onderaan: de balk mag er niet overheen
    const knoppen = modaal ? [] : live ? [
      { id: 'wo-back', icoon: 'backward.end.fill', label: 'Vorige', actief: false,
        uitgeschakeld: !!document.querySelector('#wo-back')?.disabled },
      { id: 'wo-play', icoon: document.querySelector('#wo-live')?.classList.contains('paused') ? 'play.fill' : 'pause.fill',
        label: document.querySelector('#wo-live')?.classList.contains('paused') ? 'Hervat' : 'Pauze', actief: false },
      { id: 'wo-fwd', icoon: 'forward.end.fill', label: 'Volgende', actief: false,
        uitgeschakeld: !!document.querySelector('#wo-fwd')?.disabled },
    ] : [
      { id: 'vandaag', icoon: 'stopwatch', label: 'Vandaag', actief: location.pathname === '/vandaag' },
      { id: 'agenda', icoon: 'calendar', label: 'Agenda', actief: agenda },
      { id: 'gezondheid', icoon: 'heart', label: 'Gezondheid', actief: location.pathname.startsWith('/gezondheid') },
      { id: 'account', icoon: 'person.crop.circle', label: 'Account', actief: location.pathname.startsWith('/instellingen') || location.pathname.startsWith('/account') || location.pathname.startsWith('/fases') },
    ];
    document.documentElement.classList.toggle('native-workout', !!live);
    const breed = document.documentElement.classList.contains('log-breed');
    const data = !live && !modaal && !!document.querySelector('.data-knop')
      && !document.querySelector('.pmenu[open]');
    // themakleur voor de native Log Data-knop
    const accent = getComputedStyle(document.documentElement).getPropertyValue('--accent').trim();
    const coach = document.querySelector('.data-knop')?.dataset.coach || '';  // Agenda en Gezondheid
    const ai = !!document.querySelector('.data-knop[data-ai]');
    // Bovenste knoppen op sessie/slaap: native Liquid Glass
    const balk = document.querySelector('.glasbalk');
    topEls = balk ? [...balk.querySelectorAll('a.glasknop, button.glasknop')] : [];
    const top = topEls.map((el, i) => {
      const lab = (el.getAttribute('aria-label') || el.textContent || '').trim();
      const icoon = /terug/i.test(lab) ? 'chevron.left'
        : /bewerk/i.test(lab) ? 'pencil'
        : /verwijder/i.test(lab) ? 'trash'
        : 'circle';
      return { id: 'top:' + i, icoon, label: lab, gevaar: /verwijder/i.test(lab) };
    });
    // Native Liquid Glass voor timerknoppen en terug-naar-agenda
    const glas = [];
    const voegGlas = (el, id, extra = {}) => {
      if (!el || el.hidden || getComputedStyle(el).display === 'none' || getComputedStyle(el).visibility === 'hidden') return;
      const r = el.getBoundingClientRect();
      if (r.width < 8 || r.height < 8) return;
      // alleen toevoegen als hij ontbreekt: classList.add meldt ook zonder wijziging een mutatie (eindeloze lus)
      if (!el.classList.contains('native-glas')) el.classList.add('native-glas');
      el.dataset.glas = id;
      glas.push({
        ...extra,
        id,
        label: (el.textContent || '').trim().replace(/\s+/g, ' '),
        // vaste knoppen: plek op het scherm; de rest: plek in de pagina
        x: Math.round(r.x + (extra.vast ? 0 : scrollX)), y: Math.round(r.y + (extra.vast ? 0 : scrollY)), w: Math.round(r.width), h: Math.round(r.height),
        primary: id === 'sessie' || id === 'sessie-stop'
      });
    };
    voegGlas(document.getElementById('sessie'), 'sessie');
    voegGlas(document.getElementById('sessie-log'), 'sessie-log');
    voegGlas(document.getElementById('sessie-stop'), 'sessie-stop');
    voegGlas(document.querySelector('.naar-dag'), 'naar-dag');
    voegGlas(document.getElementById('to-today'), 'to-today', { vast: true, icoon: 'arrow.uturn.backward' });
    document.querySelectorAll('.hr-schakel input').forEach((el, i) => voegGlas(el, 'schakel-' + i, { aan: el.checked }));
    const donker = document.documentElement.dataset.mode !== 'licht';
    const sig = JSON.stringify([donker, knoppen, data, accent, breed, coach, ai, top, glas]);
    if (sig === uiSig) return;
    uiSig = sig;
    bridge.postMessage({ kind: 'ui', donker, knoppen, data, accent, breed, coach, ai, top, glas });
  };

  // meteen bijwerken als een menu of paneel opent of sluit, niet pas bij de volgende seconde
  new MutationObserver((muts) => {
    // titel-vast bij scrollen mag ui/topknoppen niet laten herberekenen (voelt sloom)
    if (muts.every(m => m.type === 'attributes' && m.attributeName === 'class'
        && (m.target === document.documentElement || m.target === document.body))) {
      const t = document.documentElement.className + ' ' + document.body.className;
      if (!muts.some(m => {
        const old = m.oldValue || '';
        const neu = m.target.className || '';
        const strip = s => s.replace(/\btitel-vast\b/g, '').trim();
        return strip(old) !== strip(neu);
      })) return;
    }
    popup(); ui();
  }).observe(document.documentElement,
    { subtree: true, childList: true, attributes: true, attributeFilter: ['hidden', 'open', 'class'], attributeOldValue: true });



  const alles = () => { sessie(); ui(); popup(); };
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
  setInterval(() => { sessie(); ui(); }, 1000);
  addEventListener('storage', alles);
  addEventListener('pageshow', e => { if (e.persisted) uiSig = null; alles(); });
  addEventListener('resize', ui);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) alles(); });
  alles();
})();
