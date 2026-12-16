// de workouttab, de agenda en de sessietab liggen naast elkaar: de camera schuift naar links of rechts.
// Met de browser-overgang (View Transitions) schuiven oude en nieuwe pagina samen mee op de grafische kaart;
// zonder die ondersteuning schuift de nieuwe pagina alleen in.
(() => {
  const root = document.documentElement;
  const native = 'CSSViewTransitionRule' in window;
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const read = () => { try { const v = sessionStorage.getItem('kd-slide'); sessionStorage.removeItem('kd-slide'); return v; } catch { return null; } };
  const side = v => (v === 'links' || v === 'rechts' ? v : null);
  if (native) {
    // vlak voor het eerste beeld: de richting voor de overgang
    addEventListener('pagereveal', () => { const v = side(read()); if (v && !reduced) root.classList.add('cam-' + v); });
  } else {
    const v = side(read());
    if (v && !reduced) {
      root.classList.add('in-' + v);
      setTimeout(() => root.classList.remove('in-' + v), 600);
    }
  }
  addEventListener('pageshow', e => { if (e.persisted) root.classList.remove('uit-links', 'uit-rechts'); });
  document.addEventListener('click', e => {
    const link = e.target.closest?.('a[data-slide]');
    if (!link || e.defaultPrevented || e.button || e.metaKey || e.ctrlKey || e.shiftKey) return;
    const dir = link.dataset.slide;  // de kant waar de nieuwe pagina vandaan komt
    try { sessionStorage.setItem('kd-slide', dir); } catch {}
    if (native || reduced) return;  // gewoon doorlinken; de overgang doet de rest
    e.preventDefault();
    root.classList.add('uit-' + dir);
    setTimeout(() => { location.href = link.href; }, 180);
  });
})();
