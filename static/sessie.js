// fasen bewerken: samen hooguit de sessieduur, volgorde met de pijlen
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
  form.addEventListener('click', e => {
    const knop = e.target.closest('[data-stap]');
    if (!knop) return;
    const rij = knop.closest('.fase-bewerk'), omhoog = knop.dataset.stap === '-1';
    const ander = omhoog ? rij.previousElementSibling : rij.nextElementSibling;
    if (!ander?.classList.contains('fase-bewerk')) return;
    ander[omhoog ? 'before' : 'after'](rij);
    window.kdHaptic?.('keuze');
  });
  update();
})();
