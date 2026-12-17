// routines: lijst en editor, gebruikt op de workouts-pagina en in de instellingen
window.KDRoutines = (() => {
  const make = (tag, props = {}, ...children) => {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children);
    return node;
  };
  const ADD_ICON = '<svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5v11m0 0L7.5 10M12 14.5l4.5-4.5M4 15v1.5A3.5 3.5 0 0 0 7.5 20h9a3.5 3.5 0 0 0 3.5-3.5V15"/></svg>';
  const BURGER_ICON = '<svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M4 12h16M4 17h16"/></svg>';
  // sluit open hamburgermenu's (behalve dat van de kaart die je net aantikte)
  const closeMenus = keep => document.querySelectorAll('.rt-kaart > .ex-menu').forEach(m => {
    if (m.parentElement === keep) return;
    m.parentElement.classList.remove('menu-open');
    m.remove();
  });
  document.addEventListener('click', e => closeMenus(e.target.closest('.rt-kaart')));
  const real = r => r.oefeningen.filter(e => !e.pauze);
  const summary = r => `${real(r).length} ${real(r).length === 1 ? 'oefening' : 'oefeningen'} · ${real(r).map(e => e.naam).join(', ')}`;
  const detail = e => `${e.sets > 1 ? e.sets + ' × ' : ''}${e.doel} ${e.modus === 'tijd' ? 'sec' : 'reps'}${e.kg ? ` · ${e.kg} kg` : ''} · rust ${e.rust} s`;

  const mount = (box, opts = {}) => {
    const csrf = box.dataset.csrf;
    let list = [];
    let status = 'Laden…';
    let statusNode;
    let loadVersion = 0;

    const post = async (url, body) => {
      body.set('csrf', csrf);
      const res = await fetch(url, { method: 'POST', body, credentials: 'same-origin',
        headers: { Accept: 'application/json' } });
      if (res.redirected) {
        location.reload();
        throw new Error('Je sessie is verlopen. Log opnieuw in.');
      }
      let data = {};
      try { data = await res.json(); } catch {}
      if (!res.ok) throw new Error(data.fout || 'Dat lukte niet. Probeer het nog eens.');
      return data;
    };
    const load = async () => {
      const version = ++loadVersion;
      try {
        const res = await fetch(opts.url || '/routines/lijst', {
          credentials: 'same-origin', cache: 'no-store', headers: { Accept: 'application/json' }
        });
        if (res.redirected) { location.reload(); return; }
        if (!res.ok) throw new Error('Serverfout ' + res.status + '.');
        const data = await res.json();
        if (!Array.isArray(data.routines)) throw new Error('De routines hebben een ongeldig antwoord teruggegeven.');
        if (version !== loadVersion) return;
        list = data.routines;
        status = list.length ? '' : opts.emptyText || 'Je hebt nog geen routines.';
      } catch (error) {
        if (version !== loadVersion) return;
        status = error.message || 'Routines laden lukte niet.';
      }
      if (version === loadVersion) drawList();
    };

    // ---------- lijst ----------
    const drawList = () => {
      const cards = list.map(r => {
        const thumb = real(r).find(e => e.fotos?.length)?.fotos[0];
        const downloadable = !!opts.downloadable;
        const info = make(downloadable ? 'div' : 'button', { className: 'rt-info', ...(downloadable ? {} : { type: 'button' }) },
          thumb ? make('img', { className: 'thumb', src: thumb, alt: '', loading: 'lazy' }) : make('i', { className: 'rt-icoon', textContent: '↻' }),
          make('span', {}, make('b', { textContent: r.naam }), make('small', { textContent: summary(r) })));
        if (opts.onStart) {
          info.setAttribute('aria-label', r.naam + ' starten');
          info.addEventListener('click', () => opts.onStart(r));
        } else if (!downloadable) {
          info.setAttribute('aria-label', r.naam + ' aanpassen');
          info.addEventListener('click', () => drawForm(r));
        }
        const card = make('div', { className: 'rt-kaart' }, info);
        if (downloadable) {
          const add = make('button', { type: 'button', className: 'ex-star' });
          add.innerHTML = ADD_ICON;
          add.setAttribute('aria-label', 'Routine downloaden: ' + r.naam);
          add.setAttribute('aria-pressed', String(!!r.gedownload));
          add.classList.toggle('on', !!r.gedownload);
          add.disabled = !!r.gedownload;
          add.addEventListener('click', async () => {
            if (add.disabled) return;
            add.disabled = true;
            try {
              const saved = await post(`/routines/${r.id}/download`, new FormData());
              r.gedownload = true;
              add.classList.add('on');
              add.setAttribute('aria-pressed', 'true');
              await opts.onDownloaded?.(saved.routines);
            } catch (error) {
              add.disabled = false;
              statusNode.textContent = error.message;
            }
          });
          card.append(add);
        } else if (!opts.onStart) {
          const edit = make('button', { type: 'button', className: 'rt-edit', textContent: 'Aanpassen' });
          edit.setAttribute('aria-label', r.naam + ' aanpassen');
          edit.addEventListener('click', () => drawForm(r));
          card.append(edit);
        } else {
          // eigen routines: hamburgermenu met Aanpassen en Verwijderen, net als bij Mijn oefeningen
          const burger = make('button', { type: 'button', className: 'ex-burger' });
          burger.setAttribute('aria-label', 'Menu voor ' + r.naam);
          burger.setAttribute('aria-haspopup', 'true');
          burger.innerHTML = BURGER_ICON;
          burger.addEventListener('click', e => {
            e.stopPropagation();
            const open = card.querySelector('.ex-menu');
            closeMenus();
            if (open) return;
            const edit = make('button', { type: 'button', textContent: 'Aanpassen' });
            const remove = make('button', { type: 'button', className: 'error', textContent: 'Verwijderen uit mijn routines' });
            const menu = make('div', { className: 'ex-menu', role: 'menu' }, edit, remove);
            edit.addEventListener('click', () => { closeMenus(); drawForm(r); });
            remove.addEventListener('click', async () => {
              closeMenus();
              if (!confirm(`${r.naam} verwijderen uit Mijn routines? Je aanpassingen gaan verloren.`)) return;
              try {
                list = (await post(`/routines/mijn/${r.id}/verwijder`, new FormData())).routines;
                status = list.length ? '' : opts.emptyText || 'Je hebt nog geen routines.';
                drawList();
                opts.onChange?.(list);
              } catch (error) { statusNode.textContent = error.message; }
            });
            card.classList.add('menu-open');  // het menu komt boven de kaarten eronder
            card.append(menu);
          });
          card.append(burger);
        }
        return card;
      });
      statusNode = make('p', { className: 'muted center', textContent: status, role: 'status' });
      const children = [...cards, statusNode];
      if (!opts.onStart && !opts.downloadable) {
        const add = make('button', { type: 'button', className: 'wide ghost', textContent: '+ Routine maken' });
        add.addEventListener('click', () => drawForm(null));
        children.push(add);
      }
      box.replaceChildren(...children);
    };

    // ---------- editor ----------
    const drawForm = routine => {
      const draft = routine
        ? { id: routine.id, naam: routine.naam, oefeningen: routine.oefeningen.map(e => ({ ...e, basis: e.basis || e.naam })) }
        : { id: '', naam: '', oefeningen: [] };
      const message = make('p', { className: 'melding error', role: 'alert', hidden: true });
      const name = make('input', { type: 'text', maxLength: 60, value: draft.naam, placeholder: 'Naam van de routine' });
      name.setAttribute('aria-label', 'Naam van de routine');
      name.addEventListener('input', () => { draft.naam = name.value; });
      const rows = make('div', { className: 'rt-sets' });

      const num = (item, key, label, min, max, step) => {
        const input = make('input', { type: 'number', min, max, step: step || 1, value: item[key] ?? '', placeholder: key === 'kg' ? '0' : '' });
        input.inputMode = key === 'kg' ? 'decimal' : 'numeric';
        input.addEventListener('input', () => { item[key] = input.value === '' ? null : +input.value; });
        return make('label', {}, make('small', { textContent: label }), input);
      };
      const drawRows = () => {
        if (!draft.oefeningen.length) {
          rows.replaceChildren(make('p', { className: 'muted center', textContent: 'Voeg oefeningen toe. Ze worden achter elkaar gedaan.' }));
          return;
        }
        rows.replaceChildren(...draft.oefeningen.map((item, i) => {
          if (item.pauze) {
            const row = make('div', { className: 'rt-set rt-pauze' });
            const label = make('b', { textContent: 'Pauze' });
            const secs = make('input', { type: 'number', min: 1, max: 900, value: item.doel, inputMode: 'numeric' });
            secs.setAttribute('aria-label', 'Seconden pauze');
            secs.addEventListener('input', () => { item.doel = secs.value === '' ? null : +secs.value; });
            const drop = make('button', { type: 'button', className: 'rt-x', textContent: '×' });
            drop.setAttribute('aria-label', 'Pauze verwijderen');
            drop.addEventListener('click', () => { draft.oefeningen.splice(i, 1); drawRows(); });
            const up = make('button', { type: 'button', className: 'rt-x', textContent: '↑', disabled: i === 0 });
            up.setAttribute('aria-label', 'Omhoog');
            up.addEventListener('click', () => { draft.oefeningen.splice(i - 1, 0, draft.oefeningen.splice(i, 1)[0]); drawRows(); });
            const down = make('button', { type: 'button', className: 'rt-x', textContent: '↓', disabled: i === draft.oefeningen.length - 1 });
            down.setAttribute('aria-label', 'Omlaag');
            down.addEventListener('click', () => { draft.oefeningen.splice(i + 1, 0, draft.oefeningen.splice(i, 1)[0]); drawRows(); });
            row.append(label, make('label', { className: 'rt-sec' }, secs, make('small', { textContent: 'sec' })), make('span', {}, up, down, drop));
            return row;
          }
          const mode = make('select', {}, new Option('Reps', 'reps'), new Option('Tijd (sec)', 'tijd'));
          mode.value = item.modus;
          mode.setAttribute('aria-label', 'Reps of tijd');
          mode.addEventListener('change', () => { item.modus = mode.value; drawRows(); });
          const tools = make('span', {});
          const move = (label, text, by) => {
            const b = make('button', { type: 'button', className: 'rt-x', textContent: text, disabled: i + by < 0 || i + by >= draft.oefeningen.length });
            b.setAttribute('aria-label', label);
            b.addEventListener('click', () => { draft.oefeningen.splice(i + by, 0, draft.oefeningen.splice(i, 1)[0]); drawRows(); });
            return b;
          };
          const drop = make('button', { type: 'button', className: 'rt-x', textContent: '×' });
          drop.setAttribute('aria-label', item.naam + ' verwijderen');
          drop.addEventListener('click', () => { draft.oefeningen.splice(i, 1); drawRows(); });
          tools.append(move('Omhoog', '↑', -1), move('Omlaag', '↓', 1), drop);
          const head = make('div', { className: 'rt-kop' },
            make('span', {}, item.fotos?.length ? make('img', { className: 'thumb', src: item.fotos[0], alt: '' }) : make('i', { className: 'rt-icoon', textContent: String(i + 1) }),
              (() => {
                const own = make('input', { type: 'text', className: 'rt-naam', maxLength: 80, value: item.naam });
                own.setAttribute('aria-label', 'Naam van de oefening');
                own.addEventListener('input', () => { item.naam = own.value; });
                return own;
              })()), tools);
          return make('div', { className: 'rt-set' }, head,
            make('div', { className: 'plan-fields' }, make('label', {}, make('small', { textContent: 'Soort' }), mode),
              num(item, 'doel', item.modus === 'tijd' ? 'Seconden' : 'Reps', 1, item.modus === 'tijd' ? 7200 : 1000),
              num(item, 'sets', 'Sets', 1, 20), num(item, 'kg', 'kg', -200, 500, 'any'), num(item, 'rust', 'Rust (s)', 0, 900)));
        }));
      };
      drawRows();

      // ---------- oefening kiezen ----------
      const pick = () => {
        let filter = '', timer = 0, token = 0;
        const search = make('input', { type: 'search', placeholder: 'Zoek een oefening', maxLength: 60 });
        search.setAttribute('aria-label', 'Zoek een oefening');
        const results = make('div', {});
        const status = make('p', { className: 'muted center', role: 'status' });
        const tabs = make('div', { className: 'chips' });
        [['', 'Alle'], ['bewaard', 'Mijn oefeningen']].forEach(([value, label]) => {
          const chip = make('button', { type: 'button', className: value === filter ? 'on' : '', textContent: label });
          chip.addEventListener('click', () => { filter = value; tabs.querySelectorAll('button').forEach(c => c.classList.toggle('on', c === chip)); find(); });
          tabs.append(chip);
        });
        const add = (naam, fotos, stretch) => {
          draft.oefeningen.push({ naam, basis: naam, fotos: fotos || [], modus: stretch ? 'tijd' : 'reps', sets: stretch ? 2 : 3, doel: stretch ? 30 : 8, kg: null, rust: stretch ? 10 : 90 });
          back();
        };
        const find = async () => {
          const mine = ++token;
          status.textContent = 'Zoeken…';
          try {
            const res = await fetch(`/workouts/oefeningen?${new URLSearchParams({ spier: filter, q: search.value.trim(), pagina: 1 })}`);
            if (!res.ok) throw new Error();
            const data = await res.json();
            if (mine !== token) return;
            const typed = search.value.trim();
            const cards = data.items.map(ex => {
              const b = make('button', { type: 'button', className: 'rt-info rt-kies' },
                ex.fotos?.length ? make('img', { className: 'thumb', src: ex.fotos[0], alt: '', loading: 'lazy' }) : make('i', { className: 'rt-icoon', textContent: '+' }),
                make('span', {}, make('b', { textContent: ex.naam })));
              b.addEventListener('click', () => add(ex.naam, ex.fotos, ex.stretch));
              return make('div', { className: 'rt-kaart' }, b);
            });
            if (typed && !data.items.some(ex => ex.naam.toLowerCase() === typed.toLowerCase())) {
              const own = make('button', { type: 'button', className: 'wide ghost', textContent: `"${typed}" als eigen oefening toevoegen` });
              own.addEventListener('click', () => add(typed.slice(0, 80), [], false));
              cards.push(own);
            }
            results.replaceChildren(...cards);
            status.textContent = data.items.length ? '' : 'Niets gevonden.';
          } catch { status.textContent = 'Zoeken lukte niet.'; }
        };
        search.addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(find, 250); });
        const cancel = make('button', { type: 'button', className: 'tekstknop', textContent: 'Terug naar de routine' });
        cancel.addEventListener('click', back);
        box.replaceChildren(search, tabs, results, status, cancel);
        search.focus();
        find();
      };

      const more = make('button', { type: 'button', className: 'wide ghost', textContent: '+ Oefening toevoegen' });
      more.addEventListener('click', pick);
      const pause = make('button', { type: 'button', className: 'wide ghost', textContent: '+ Pauze toevoegen' });
      pause.addEventListener('click', () => {
        let previous = -1, at = -1;
        draft.oefeningen.forEach((item, i) => {
          if (item.pauze) return;
          if (previous >= 0 && i === previous + 1 && at < 0) at = i;
          previous = i;
        });
        if (at < 0) {
          message.textContent = 'Voeg eerst twee workouts toe zonder pauze ertussen.';
          message.hidden = false;
          return;
        }
        message.hidden = true;
        draft.oefeningen.splice(at, 0, { pauze: true, doel: 60 });
        drawRows();
      });
      const save = make('button', { type: 'button', className: 'wide big', textContent: 'Bewaar routine' });
      save.addEventListener('click', async () => {
        message.hidden = true;
        const body = new FormData();
        body.set('id', draft.id);
        body.set('naam', draft.naam.trim());
        body.set('oefeningen', JSON.stringify(draft.oefeningen.map(e => e.pauze ? { pauze: true, doel: e.doel } : ({ naam: e.naam, basis: e.basis || '', modus: e.modus, sets: e.sets ?? 1, doel: e.doel, kg: e.kg, rust: e.rust ?? 0 }))));
        save.disabled = true;
        try {
          // een eigen routine (opts.onStart) wordt apart van de gedeelde catalogus opgeslagen
          list = (await post(opts.onStart ? '/routines/mijn/opslaan' : '/routines/opslaan', body)).routines;
          status = '';
          drawList();
          opts.onChange?.(list);
        } catch (error) {
          message.textContent = error.message;
          message.hidden = false;
          save.disabled = false;
        }
      });
      const cancel = make('button', { type: 'button', className: 'tekstknop', textContent: 'Annuleren' });
      cancel.addEventListener('click', drawList);
      const extra = [];
      if (draft.id) {
        const drop = make('button', { type: 'button', className: 'tekstknop error', textContent: 'Routine verwijderen' });
        drop.addEventListener('click', async () => {
          if (!confirm(`${draft.naam} verwijderen?`)) return;
          try {
            list = (await post(opts.onStart ? `/routines/mijn/${draft.id}/verwijder` : `/routines/${draft.id}/verwijder`, new FormData())).routines;
            status = list.length ? '' : opts.emptyText || 'Je hebt nog geen routines.';
            drawList();
            opts.onChange?.(list);
          } catch (error) { message.textContent = error.message; message.hidden = false; }
        });
        extra.push(drop);
      }
      const back = () => {
        drawRows();
        box.replaceChildren(make('div', { className: 'group rt-form' }, name), rows, more, pause, message, save, cancel, ...extra);
      };
      back();
      if (!draft.id) name.focus();
    };

    drawList();
    load();
    return { reload: load };
  };
  return { mount };
})();
