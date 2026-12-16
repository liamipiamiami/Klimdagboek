// pagina's schuiven in: de workouttab komt van links, de trainingstab van rechts (data-slide op een link)
(() => {
  const root = document.documentElement;
  let dir = null;
  try { dir = sessionStorage.getItem('kd-slide'); sessionStorage.removeItem('kd-slide'); } catch {}
  if (dir === 'links' || dir === 'rechts') {
    root.classList.add('in-' + dir);
    setTimeout(() => root.classList.remove('in-' + dir), 600);
  }
  addEventListener('pageshow', e => { if (e.persisted) root.classList.remove('uit-links', 'uit-rechts'); });
  document.addEventListener('click', e => {
    const link = e.target.closest?.('a[data-slide]');
    if (!link || e.defaultPrevented || e.button || e.metaKey || e.ctrlKey || e.shiftKey) return;
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    e.preventDefault();
    const side = link.dataset.slide;  // de kant waar de nieuwe pagina vandaan komt
    try { sessionStorage.setItem('kd-slide', side); } catch {}
    root.classList.add('uit-' + side);
    setTimeout(() => { location.href = link.href; }, 180);
  });
})();
