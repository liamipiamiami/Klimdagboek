// zijmenu: markeer het onderdeel dat in beeld is
const links = document.querySelectorAll('.zij a');
const kijk = new IntersectionObserver(es => es.forEach(e => {
  if (e.isIntersecting) links.forEach(a => a.classList.toggle('on', a.hash === '#' + e.target.id));
}), { rootMargin: '-45% 0px -50% 0px' });
document.querySelectorAll('.gezond section').forEach(s => kijk.observe(s));
