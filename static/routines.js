// routines: lijst en editor, gebruikt op de workouts-pagina en in de instellingen
window.KDRoutines = (() => {
  const make = (tag, props = {}, ...children) => {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children);
    return node;
  };
  const unit = r => r.modus === 'tijd' ? 'sec' : 'reps';
  const summary = r => `${r.sets.length} sets · ${r.sets.map(s => s.doel).join(' / ')} ${unit(r)}${r.sets.some(s => s.kg) ? ` · ${r.sets.map(s => s.kg || 0).join(' / ')} kg` : ''}`;
  const fileName = url => (url || '').split('/').pop() || null;

  const mount = (box, opts = {}) => {
    const csrf = box.dataset.csrf;
    let list = [];
    let status = 'Laden…';

    const post = async (url, body) => {
      body.set('csrf', csrf);
      const res = await fetch(url, { method: 'POST', body });
      let data = {};
      try { data = await res.json(); } catch {}
      if (!res.ok) throw new Error(data.fout || 'Dat lukte niet. Probeer het nog eens.');
      return data;
    };
    const load = async () => {
      try {
        const res = await fetch('/routines/lijst');
        if (!res.ok) throw new Error();
        list = (await res.json()).routines;
        status = list.length ? '' : 'Je hebt nog geen routines.';
      } catch { status = 'Routines laden lukte niet.'; }
      drawList();
    };

    // ---------- lijst ----------
    const drawList = () => {
      const cards = list.map(r => {
        const thumb = r.sets.find(s => s.foto)?.foto;
        const info = make('button', { type: 'button', className: 'rt-info' },
          thumb ? make('img', { className: 'thumb', src: thumb, alt: '', loading: 'lazy' }) : make('i', { className: 'rt-icoon', textContent: '↻' }),
          make('span', {}, make('b', { textContent: r.naam }), make('small', { textContent: summary(r) })));
        info.setAttribute('aria-label', r.naam + (opts.onStart ? ' starten' : ' aanpassen'));
        info.addEventListener('click', () => (opts.onStart ? opts.onStart(r) : drawForm(r)));
        const edit = make('button', { type: 'button', className: 'rt-edit', textContent: 'Aanpassen' });
        edit.setAttribute('aria-label', r.naam + ' aanpassen');
        edit.addEventListener('click', () => drawForm(r));
        return make('div', { className: 'rt-kaart' }, info, edit);
      });
      const add = make('button', { type: 'button', className: opts.onStart ? 'tekstknop' : 'wide ghost', textContent: '+ Routine maken' });
      add.addEventListener('click', () => drawForm(null));
      box.replaceChildren(...cards, make('p', { className: 'muted center', textContent: status, role: 'status' }), add);
    };

    // ---------- editor ----------
    const drawForm = routine => {
      const draft = routine
        ? { id: routine.id, naam: routine.naam, modus: routine.modus, sets: routine.sets.map(s => ({ ...s, file: null })) }
        : { id: '', naam: '', modus: 'reps', sets: [{ doel: 8, kg: null, rust: 90, foto: null, file: null }] };
      const message = make('p', { className: 'melding error', role: 'alert', hidden: true });
      const name = make('input', { type: 'text', maxLength: 60, value: draft.naam, placeholder: 'Naam van de routine' });
      name.setAttribute('aria-label', 'Naam van de routine');
      name.addEventListener('input', () => { draft.naam = name.value; });
      const mode = make('select', {}, new Option('Reps', 'reps'), new Option('Tijd (seconden)', 'tijd'));
      mode.value = draft.modus;
      mode.setAttribute('aria-label', 'Reps of tijd');
      const rows = make('div', { className: 'rt-sets' });

      const num = (set, key, label, min, max, step) => {
        const input = make('input', { type: 'number', min, max, step: step || 1, value: set[key] ?? '', placeholder: key === 'kg' ? '0' : '' });
        input.inputMode = key === 'kg' ? 'decimal' : 'numeric';
        input.addEventListener('input', () => { set[key] = input.value === '' ? null : +input.value; });
        return make('label', {}, make('small', { textContent: label }), input);
      };
      const drawRows = () => {
        const doelLabel = draft.modus === 'tijd' ? 'Seconden' : 'Reps';
        rows.replaceChildren(...draft.sets.map((set, i) => {
          const file = make('input', { type: 'file', accept: 'image/*', hidden: true });
          const pick = make('button', { type: 'button', className: 'rt-foto' });
          const showPhoto = () => {
            pick.replaceChildren();
            if (set.file) pick.append(make('i', { className: 'rt-icoon', textContent: '✓' }), make('span', { textContent: 'Nieuw plaatje gekozen' }));
            else if (set.foto) pick.append(make('img', { className: 'thumb', src: set.foto, alt: '' }), make('span', { textContent: 'Ander plaatje kiezen' }));
            else pick.append(make('i', { className: 'rt-icoon', textContent: '+' }), make('span', { textContent: 'Plaatje voor deze set' }));
          };
          showPhoto();
          pick.addEventListener('click', () => file.click());
          file.addEventListener('change', () => { set.file = file.files[0] || null; showPhoto(); drawRows(); });
          const parts = [make('div', { className: 'rt-kop' }, make('b', { textContent: `Set ${i + 1}` }))];
          const tools = make('span', {});
          if (set.foto || set.file) {
            const clear = make('button', { type: 'button', className: 'tekstknop', textContent: 'Plaatje weg' });
            clear.addEventListener('click', () => { set.foto = null; set.file = null; drawRows(); });
            tools.append(clear);
          }
          if (draft.sets.length > 1) {
            const drop = make('button', { type: 'button', className: 'rt-x', textContent: '×' });
            drop.setAttribute('aria-label', `Set ${i + 1} verwijderen`);
            drop.addEventListener('click', () => { draft.sets.splice(i, 1); drawRows(); });
            tools.append(drop);
          }
          parts[0].append(tools);
          return make('div', { className: 'rt-set' }, ...parts,
            make('div', { className: 'plan-fields' }, num(set, 'doel', doelLabel, 1, draft.modus === 'tijd' ? 7200 : 1000),
              num(set, 'kg', 'kg', -200, 500, 'any'), num(set, 'rust', 'Rust (s)', 0, 900)),
            pick, file);
        }));
      };
      mode.addEventListener('change', () => { draft.modus = mode.value; drawRows(); });
      drawRows();

      const more = make('button', { type: 'button', className: 'wide ghost', textContent: '+ Set toevoegen' });
      more.addEventListener('click', () => {
        if (draft.sets.length >= 20) return;
        const last = draft.sets[draft.sets.length - 1];
        draft.sets.push({ doel: last.doel, kg: last.kg, rust: last.rust, foto: last.foto, file: null });
        drawRows();
      });
      const save = make('button', { type: 'button', className: 'wide big', textContent: 'Bewaar routine' });
      save.addEventListener('click', async () => {
        message.hidden = true;
        const body = new FormData();
        body.set('id', draft.id);
        body.set('naam', draft.naam.trim());
        body.set('modus', draft.modus);
        body.set('sets', JSON.stringify(draft.sets.map(s => ({ doel: s.doel, kg: s.kg, rust: s.rust ?? 0, foto: s.file ? null : fileName(s.foto) }))));
        draft.sets.forEach((s, i) => { if (s.file) body.set('foto_' + i, s.file); });
        save.disabled = true;
        try {
          list = (await post('/routines/opslaan', body)).routines;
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
            list = (await post(`/routines/${draft.id}/verwijder`, new FormData())).routines;
            status = list.length ? '' : 'Je hebt nog geen routines.';
            drawList();
            opts.onChange?.(list);
          } catch (error) { message.textContent = error.message; message.hidden = false; }
        });
        extra.push(drop);
      }
      box.replaceChildren(make('div', { className: 'group rt-form' }, name, mode), rows, more, message, save, cancel, ...extra);
      name.focus();
    };

    drawList();
    load();
    return { reload: load };
  };
  return { mount };
})();
