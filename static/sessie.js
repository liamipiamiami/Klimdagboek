// fasen bewerken: samen hooguit de sessieduur, volgorde door te swipen
(() => {
  const form = document.querySelector('#fasen-form');
  if (!form) return;
  const totaal = +form.dataset.totaal;
  const sliders = () => [...form.querySelectorAll('input[type=range]')];
  const som = lijst => lijst.reduce((t, s) => t + +s.value, 0);
  const update = () => {
    sliders().forEach(s => { s.closest('.fase-bewerk').querySelector('output').textContent = `${s.value} min`; });
    form.querySelector('#verdeeld').textContent = `${som(sliders())} van ${totaal} min verdeeld`;
  };
  form.addEventListener('input', e => {
    const vrij = totaal - som(sliders().filter(s => s !== e.target));
    e.target.value = Math.min(+e.target.value, Math.max(0, vrij));
    update();
  });
  // volgorde: swipe een fase op zijn naam omhoog of omlaag. De buren schuiven, zodat de rij de aanraking houdt.
  let rij = null;
  form.addEventListener('pointerdown', e => {
    const greep = e.target.closest('.fase-greep');
    if (!greep) return;
    rij = greep.closest('.fase-bewerk');
    rij.classList.add('sleept');
    greep.setPointerCapture(e.pointerId);
    window.kdHaptic?.('keuze');
  });
  form.addEventListener('pointermove', e => {
    if (!rij) return;
    for (;;) {
      const voor = rij.previousElementSibling, na = rij.nextElementSibling;
      const midden = el => { const r = el.getBoundingClientRect(); return r.top + r.height / 2; };
      if (voor?.matches('.fase-bewerk') && e.clientY < midden(voor)) rij.after(voor);
      else if (na?.matches('.fase-bewerk') && e.clientY > midden(na)) rij.before(na);
      else return;
      window.kdHaptic?.('keuze');
    }
  });
  const laat = () => { rij?.classList.remove('sleept'); rij = null; };
  form.addEventListener('pointerup', laat);
  form.addEventListener('pointercancel', laat);
  update();
})();
