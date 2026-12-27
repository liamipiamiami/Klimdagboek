// sessieverloop: sleep een fase naar een andere plek (pointer-events, want HTML-drag werkt niet op de iPhone)
document.querySelectorAll('[data-volgorde]').forEach(kaart => {
  const regels = () => [...kaart.querySelectorAll('.fase-regel')];
  const volgorde = () => regels().map(r => r.dataset.key).join(',');
  regels().forEach(regel => regel.addEventListener('pointerdown', e => {
    if (e.button) return;
    e.preventDefault();
    const voor = volgorde();
    regel.classList.add('sleept');
    window.kdHaptic?.('licht');
    const sleep = m => {
      const andere = regels().filter(r => r !== regel);
      const onder = andere.find(r => { const v = r.getBoundingClientRect(); return m.clientY < v.top + v.height / 2; });
      const volgende = onder || andere[andere.length - 1].nextElementSibling;
      if (regel.nextElementSibling === volgende) return;
      kaart.insertBefore(regel, volgende);
      window.kdHaptic?.('keuze');
    };
    const los = async l => {
      removeEventListener('pointermove', sleep);
      removeEventListener('pointerup', los);
      removeEventListener('pointercancel', los);
      regel.classList.remove('sleept');
      if (volgorde() === voor) return;
      if (l.type === 'pointercancel') return location.reload();
      const body = new FormData();
      body.set('csrf', document.querySelector('meta[name=kd-csrf]').content);
      body.set('volgorde', volgorde());
      try {
        const res = await fetch(kaart.dataset.volgorde, { method: 'POST', body });
        if (!res.ok || res.redirected) throw 0;
      } catch { alert('Volgorde opslaan lukte niet.'); }
      location.reload();
    };
    addEventListener('pointermove', sleep);
    addEventListener('pointerup', los);
    addEventListener('pointercancel', los);
  }));
});

// grafieken: houd je vinger erop en schuif, de waarden staan erboven
(() => {
  // hartslaglijn aan of uit, per grafiek onthouden
  document.querySelectorAll('[data-hr]').forEach(vink => {
    const sleutel = 'kd-hr-' + vink.dataset.hr, vak = vink.closest('.kaartje, #verloop');
    const zet = () => vak.classList.toggle('zonder-hr', !vink.checked);
    try { vink.checked = localStorage.getItem(sleutel) !== 'uit'; } catch {}
    vink.addEventListener('change', () => { zet(); try { localStorage.setItem(sleutel, vink.checked ? 'aan' : 'uit'); } catch {} });
    zet();
  });

  const klok = t => new Date(t * 1000).toLocaleTimeString('nl-NL', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Amsterdam' });
  const maak = (naam, attrs) => {
    const el = document.createElementNS('http://www.w3.org/2000/svg', naam);
    Object.entries(attrs).forEach(([k, v]) => el.setAttribute(k, v));
    return el;
  };
  // hartslag op tijdstip t; niets als er rond dat moment niet gemeten is
  const meting = (hr, t) => {
    const i = hr.findIndex(p => p[0] >= t), na = hr[i], voor = i < 0 ? hr[hr.length - 1] : hr[i - 1];
    if (voor && na && na[0] - voor[0] <= 600) return voor[1] + (na[1] - voor[1]) * (t - voor[0]) / (na[0] - voor[0] || 1);
    const dichtst = [voor, na].find(p => p && Math.abs(p[0] - t) <= 600);
    return dichtst ? dichtst[1] : null;
  };

  document.querySelectorAll('svg[data-graf]').forEach(svg => {
    const g = JSON.parse(svg.dataset.graf);
    const lijn = maak('line', { class: 'cursor', y1: 0, y2: g.h }), punt = maak('circle', { class: 'punt', r: 4.5 });
    svg.append(lijn, punt);
    const uit = document.createElement('div');
    uit.className = 'graf-uit';
    uit.innerHTML = '<b></b><span><i></i><em></em></span><small></small>';
    svg.before(uit);
    const [groot, midden, onder] = uit.children, [stip, tekst] = midden.children;
    const balken = svg.querySelectorAll('rect.fase');
    let vorig = null, vast = false;

    const toon = (waarde, naam, tijd, klasse) => {
      groot.textContent = waarde;
      tekst.textContent = naam;
      onder.textContent = tijd;
      stip.setAttribute('class', klasse || '');
      stip.hidden = !klasse;
    };
    const los = () => {
      vast = false;
      vorig = null;
      lijn.style.display = punt.style.display = 'none';
      balken.forEach(r => r.classList.remove('uit'));
      const [waarde, naam, tijd] = g.kop;
      const verborgen = g.schaal && g.kop[1] === 'Gemiddeld' && svg.closest('.zonder-hr');
      toon(verborgen ? tijd : waarde, verborgen ? 'Sessie' : naam, verborgen ? '' : tijd);
    };
    const wijs = e => {
      const vlak = svg.getBoundingClientRect(), breed = svg.viewBox.baseVal.width;
      const x = Math.min(g.x + g.w, Math.max(g.x, (e.clientX - vlak.left) / vlak.width * breed));
      const t = g.van + (g.tot - g.van) * (x - g.x) / g.w;
      const nr = g.delen.findIndex(([a, b]) => t >= a && t <= b), deel = g.delen[nr];
      lijn.setAttribute('x1', x); lijn.setAttribute('x2', x);
      lijn.style.display = '';
      balken.forEach((r, i) => r.classList.toggle('uit', nr >= 0 && i !== nr));
      if (vorig !== null && vorig !== nr) window.kdHaptic?.('keuze');
      vorig = nr;
      const bpm = g.schaal && !svg.closest('.zonder-hr') ? meting(g.hr, t) : null;
      punt.style.display = bpm === null ? 'none' : '';
      if (bpm !== null) {
        const [boven, hoogte, laag, hoog] = g.schaal;
        punt.setAttribute('cx', x);
        punt.setAttribute('cy', boven + (hoog - bpm) / (hoog - laag) * hoogte);
      }
      const hart = bpm === null ? '' : `${Math.round(bpm)} bpm`, fase = deel?.[2] || '';
      const tijd = g.relatief ? `na ${Math.round((t - g.van) / 60)} min` : klok(t);
      toon(hart || fase || '–', hart ? fase : '', tijd, deel?.[3]);
    };

    svg.addEventListener('pointerdown', e => {
      vast = true;
      try { svg.setPointerCapture(e.pointerId); } catch {}
      window.kdHaptic?.('keuze');
      wijs(e);
    });
    svg.addEventListener('pointermove', e => { if (vast || e.pointerType === 'mouse') wijs(e); });
    ['pointerup', 'pointercancel'].forEach(soort => svg.addEventListener(soort, los));
    svg.addEventListener('pointerleave', e => { if (e.pointerType === 'mouse') los(); });
    svg.addEventListener('contextmenu', e => e.preventDefault());
    const vink = svg.closest('#verloop')?.querySelector('[data-hr]') || svg.closest('.kaartje')?.querySelector('[data-hr]');
    vink?.addEventListener('change', los);
    los();
  });
})();
