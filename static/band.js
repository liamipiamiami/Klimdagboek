// hartslagband koppelen en ontkoppelen (alleen in de iPhone-app)
(() => {
  const bridge = window.webkit?.messageHandlers?.kd, $ = s => document.querySelector(s);
  if (!bridge) return;
  const send = (actie, extra = {}) => bridge.postMessage({ kind: 'hartslag', actie, ...extra });
  let data = { status: 'uit', apparaten: [] };
  const draw = () => {
    $('#band').hidden = false;
    $('#band-status').textContent = { uit: 'Geen hartslagband gekozen.', zoeken: 'Zoeken… zet in Google Health "Hartslag delen" aan.',
      verbinden: 'Verbinden…', verbonden: `${data.naam || 'Band'} verbonden`, geenbluetooth: 'Zet Bluetooth aan en geef de app toestemming.' }[data.status] || '';
    $('#band-knop').textContent = ['uit', 'geenbluetooth'].includes(data.status) ? 'Fitbit Air verbinden' : data.status === 'zoeken' ? 'Stop zoeken' : 'Ontkoppel Fitbit Air';
    $('#band-lijst').replaceChildren(...(data.status === 'zoeken' ? data.apparaten || [] : []).map(a => {
      const b = document.createElement('button');
      b.type = 'button'; b.className = 'wide'; b.textContent = a.naam;
      b.onclick = () => send('kies', { id: a.id });
      return b;
    }));
  };
  window.kdHartslag = d => { data = d; draw(); };
  $('#band-knop').onclick = () => send(['uit', 'geenbluetooth'].includes(data.status) ? 'zoek' : data.status === 'zoeken' ? 'stop' : 'wis');
  send('sessie', { start: (() => { try { return JSON.parse(localStorage.getItem('kd-sessie-' + $('meta[name=kd-user]').content))?.start || 0; } catch { return 0; } })() });
  draw();
})();
