'use strict';
/* global api, CodeMirror, TEMPLATES */

// ---------------------------------------------------------------- helpers
function h(tag, props, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue;
    if (k === 'class') el.className = v;
    else if (k === 'style' && typeof v === 'object') Object.assign(el.style, v);
    else if (k.startsWith('on')) el.addEventListener(k.slice(2).toLowerCase(), v);
    else if (k === 'html') el.innerHTML = v;
    else if (k in el && typeof v !== 'string') el[k] = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  for (const kid of kids.flat(Infinity)) {
    if (kid === null || kid === undefined || kid === false) continue;
    el.append(kid instanceof Node ? kid : document.createTextNode(String(kid)));
  }
  return el;
}
const hash = (s) => { let x = 0; for (const c of String(s)) x = (x * 31 + c.charCodeAt(0)) | 0; return Math.abs(x); };
const $ = (sel) => document.querySelector(sel);

let S = null;
let route = 'gallery';
let category = 'Все';
let query = '';
let lastLocalEdit = 0;
const openSettings = new Set();

function toast(text) {
  const t = $('#toast');
  t.textContent = text;
  t.classList.add('show');
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => t.classList.remove('show'), 2400);
}

function defaultsOf(schema) {
  const o = {};
  for (const f of schema || []) if (f.key) o[f.key] = f.default;
  return o;
}
const allDefs = () => [...S.builtIns, ...S.custom];
const defById = (id) => allDefs().find((d) => d.id === id);

// ---------------------------------------------------------------- live previews (iframes)
const previewDesks = new Map();
window.__deskPreview = (scope, settings) => {
  const listeners = new Set();
  const desk = {
    instanceId: scope,
    settings,
    onSettings(cb) { if (typeof cb === 'function') listeners.add(cb); },
    async system() {
      const s = await api.preview.system();
      try {
        const b = await navigator.getBattery();
        s.battery = b.level === 1 && b.charging && b.chargingTime === 0 ? null : { percent: b.level * 100, charging: b.charging };
      } catch { s.battery = null; }
      return s;
    },
    storage: {
      async get(k, f = null) { const v = await api.preview.get(scope, String(k)); return v === null || v === undefined ? f : v; },
      set: (k, v) => api.preview.set(scope, String(k), JSON.parse(JSON.stringify(v ?? null))),
      remove: (k) => api.preview.set(scope, String(k), null),
    },
    open: (u) => api.preview.open(String(u)),
    _emit(v) { desk.settings = v; listeners.forEach((cb) => { try { cb(v); } catch (e) { console.error(e); } }); },
  };
  previewDesks.set(scope, desk);
  return desk;
};

function srcdoc(baseURL, html, scope, settings) {
  const body = String(html).replace(/^\s*<!doctype[^>]*>/i, '');
  return `<!doctype html><base href="${baseURL}"><style>:where(html){background:transparent}:where(body){margin:0}</style>` +
    `<script>window.desk=parent.__deskPreview(${JSON.stringify(scope)},${JSON.stringify(settings || {})})<\/script>` + body;
}

const frameCache = new Map();
/** A widget rendered like on the desktop, scaled to fit maxW × maxH. Cached so re-renders don't reload it. */
function widgetFrame({ manifest, html, baseURL, scope, settings, maxW, maxH, interactive = false, cache = true }) {
  const s = Math.min(1, maxW / manifest.width, maxH / manifest.height);
  const key = [scope, manifest.width, manifest.height, manifest.background, manifest.cornerRadius, maxW, maxH, hash(html)].join('|');
  if (cache && frameCache.has(key)) return frameCache.get(key);
  const wrap = h('div', {
    class: `wf ${manifest.background === 'glass' ? 'glass' : ''} ${interactive ? '' : 'static'}`,
    style: { width: manifest.width * s + 'px', height: manifest.height * s + 'px', borderRadius: manifest.cornerRadius * s + 'px' },
  });
  const iframe = h('iframe', { width: manifest.width, height: manifest.height, style: { transform: `scale(${s})` } });
  iframe.srcdoc = srcdoc(baseURL, html, scope, settings);
  wrap.append(iframe);
  if (cache) frameCache.set(key, wrap);
  return wrap;
}

// ---------------------------------------------------------------- navigation
const NAV = [
  ['Виджеты', [['gallery', '▦', 'Галерея'], ['desktop', '🖥', 'На рабочем столе', () => S.instances.length], ['mine', '👤', 'Мои виджеты', () => S.custom.length]]],
  ['Эффекты', [['winter', '❄', 'Зима', () => (S.settings.winter.enabled ? 'вкл' : '')]]],
  ['Разработка', [['editor', '</>', 'Редактор'], ['docs', '📖', 'Документация']]],
];

function renderNav() {
  const nav = $('#nav');
  nav.replaceChildren(...NAV.map(([title, items]) => [
    h('h6', {}, title),
    items.map(([id, icon, label, badge]) => {
      const b = badge ? badge() : '';
      return h('a', { class: route === id ? 'on' : '', onclick: () => go(id) },
        h('span', { class: 'ic' }, icon), label, b ? h('span', { class: 'badge' }, b) : null);
    }),
  ]).flat(2));
  $('#sw-layout').checked = S.settings.layoutMode;
  $('#sw-snap').checked = S.settings.snapping;
  $('#sw-hidden').checked = S.settings.hidden;
}

function go(r) {
  if (route === 'editor' && r !== 'editor') stashEditor();
  route = r;
  render();
}

function render() {
  if (!S) return;
  renderNav();
  const page = $('#page');
  page.scrollTop = 0;
  const pages = { gallery: pageGallery, desktop: pageDesktop, mine: pageMine, editor: pageEditor, winter: pageWinter, docs: pageDocs };
  page.replaceChildren(pages[route]());
  if (route === 'editor') mountEditor();
}

/** Called when main pushes new state; avoids rebuilding the page under the user's fingers. */
function softRender() {
  renderNav();
  if (route === 'editor') return;
  if (Date.now() - lastLocalEdit < 800) return;
  const st = $('#page').scrollTop;
  render();
  $('#page').scrollTop = st;
}

// ---------------------------------------------------------------- pages
function pageHead(title, subtitle, ...right) {
  return h('div', { class: 'page-head' }, h('div', {}, h('h1', {}, title), h('p', {}, subtitle)), h('div', { class: 'row' }, ...right));
}

function pageGallery() {
  const cats = ['Все', 'Время', 'Система', 'Продуктивность', 'Информация'];
  const items = S.builtIns.filter((d) => (category === 'Все' || d.manifest.category === category) &&
    (!query || (d.manifest.name + ' ' + d.manifest.summary).toLowerCase().includes(query.toLowerCase())));
  const hero = h('div', { class: 'hero' }, h('div', { class: 'wall w3' }),
    h('div', {},
      h('h2', {}, 'Виджеты для рабочего стола'),
      h('p', {}, 'Выберите готовый виджет или напишите свой на HTML, CSS и JavaScript. Перетаскивайте их с зажатым Ctrl или в режиме перемещения — они прилипают друг к другу.'),
      h('div', { class: 'row' },
        h('button', { class: 'btn primary', onclick: () => { newEditor(); go('editor'); } }, '</>  Создать свой виджет'),
        h('button', { class: 'btn', onclick: () => api.setSetting('layoutMode', !S.settings.layoutMode) },
          S.settings.layoutMode ? '✓ Готово' : '✥  Расставить виджеты'))),
    h('div', { class: 'side' },
      ...['builtin.analog', 'builtin.clock'].map(defById).filter(Boolean).map((d) => widgetFrame({
        manifest: d.manifest, html: d.html, baseURL: d.folderURL, scope: 'hero.' + d.id,
        settings: defaultsOf(d.manifest.settings), maxW: d.id === 'builtin.analog' ? 120 : 230, maxH: 120 }))));
  const search = h('input', { class: 'search', placeholder: 'Поиск виджетов', value: query,
    oninput: (e) => { query = e.target.value; const pos = e.target.selectionStart; render(); const s = $('.search'); s.focus(); s.setSelectionRange(pos, pos); } });
  return h('div', {}, hero,
    h('div', { class: 'chips' }, cats.map((c) => h('button', { class: 'chip ' + (c === category ? 'on' : ''), onclick: () => { category = c; render(); } }, c)), search),
    items.length ? h('div', { class: 'grid' }, items.map(card)) :
      h('div', { class: 'empty' }, h('div', { class: 'big' }, '🔍'), h('h3', {}, 'Ничего не найдено')));
}

function card(def) {
  const count = S.instances.filter((i) => i.widgetId === def.id).length;
  const m = def.manifest;
  return h('div', { class: 'card' },
    h('div', { class: 'stage' }, h('div', { class: `wall w${def.id === 'builtin.minimal' ? 4 : hash(def.id) % 4}` }),
      widgetFrame({ manifest: m, html: def.html, baseURL: def.folderURL, scope: 'preview.' + def.id,
                    settings: defaultsOf(m.settings), maxW: 250, maxH: 150 })),
    h('div', { class: 'body' },
      h('h3', {}, h('span', {}, m.icon), m.name, count ? h('span', { class: 'on-desk' }, 'на столе · ' + count) : null,
        m.settings.length ? h('span', { title: 'Есть настройки', style: { marginLeft: count ? '0' : 'auto', opacity: .6 } }, '⚙') : null),
      h('div', { class: 'desc' }, m.summary || ' '),
      h('div', { class: 'actions' },
        h('button', { class: 'btn primary', onclick: () => api.add(def.id) }, '＋  Добавить'),
        h('button', { class: 'btn', title: 'Открыть копию в редакторе', onclick: () => { loadEditor(def, def.isBuiltIn); go('editor'); } }, '</>'),
        def.isBuiltIn ? null : h('button', { class: 'btn danger', title: 'Удалить', onclick: () => confirmDelete(def) }, '🗑'))));
}

function confirmDelete(def) {
  if (confirm(`Удалить «${def.manifest.name}»? Его копии будут убраны с рабочего стола.`)) api.deleteCustom(def.id);
}

function pageDesktop() {
  const head = pageHead('На рабочем столе', 'Размещённые виджеты: прозрачность, размер, слой и собственные настройки.',
    S.instances.length ? [
      h('button', { class: 'btn ' + (S.settings.layoutMode ? 'on' : ''), onclick: () => api.setSetting('layoutMode', !S.settings.layoutMode) }, '✥  Перемещение'),
      h('button', { class: 'btn ' + (S.settings.snapping ? 'on' : ''), title: 'Виджеты прилипают к краям и центрам друг друга. Alt — двигать свободно',
                    onclick: () => api.setSetting('snapping', !S.settings.snapping) }, '⊞  Привязка'),
      h('button', { class: 'btn danger', onclick: () => confirm('Убрать все виджеты с рабочего стола?') && api.removeAll() }, 'Убрать все'),
    ] : []);
  if (!S.instances.length) {
    return h('div', {}, head, h('div', { class: 'empty' }, h('div', { class: 'big' }, '🖥'), h('h3', {}, 'Пока пусто'),
      h('div', {}, 'Добавьте виджеты из галереи — они появятся прямо на рабочем столе.'),
      h('div', { class: 'row' }, h('button', { class: 'btn primary', onclick: () => go('gallery') }, 'Открыть галерею'))));
  }
  return h('div', {}, head, S.instances.map(instRow));
}

function instRow(inst) {
  const def = defById(inst.widgetId);
  if (!def) return null;
  const m = def.manifest;
  const upd = (patch) => { lastLocalEdit = Date.now(); Object.assign(inst, patch); api.update({ id: inst.id, ...patch }); };
  const settings = { ...defaultsOf(m.settings), ...(inst.settings || {}) };
  const scope = 'row.' + inst.id;
  const slider = (label, key, min, max, step, fmt) => h('div', { class: 'slider' }, label,
    h('input', { type: 'range', min, max, step, value: inst[key], oninput: (e) => { upd({ [key]: +e.target.value }); e.target.nextSibling.textContent = fmt(+e.target.value); } }),
    h('span', {}, fmt(inst[key])));
  const isOpen = openSettings.has(inst.id);
  const el = h('div', { class: 'inst', id: 'inst-' + inst.id },
    h('div', { class: 'inst-main' },
      h('div', { class: 'thumb' }, h('div', { class: `wall w${def.id === 'builtin.minimal' ? 4 : hash(def.id) % 4}` }),
        widgetFrame({ manifest: m, html: def.html, baseURL: def.folderURL, scope, settings, maxW: 132, maxH: 86, cache: false })),
      h('div', { class: 'meta' },
        h('div', { class: 'title' }, m.icon, ' ', m.name, inst.locked ? h('span', { title: 'Закреплён' }, '🔒') : null,
          h('div', { class: 'tools' },
            m.settings.length ? h('button', { class: 'btn sm ' + (isOpen ? 'on' : ''), onclick: () => { isOpen ? openSettings.delete(inst.id) : openSettings.add(inst.id); render(); } }, '⚙  Настроить') : null,
            h('button', { class: 'btn sm ghost', title: 'Подсветить на столе', onclick: () => api.reveal(inst.id) }, '👁'),
            h('button', { class: 'btn sm ghost', title: 'Перезагрузить', onclick: () => api.reload(inst.id) }, '↻'),
            h('button', { class: 'btn sm ghost', title: inst.locked ? 'Открепить' : 'Закрепить', onclick: () => api.update({ id: inst.id, locked: !inst.locked }) }, inst.locked ? '🔒' : '🔓'),
            h('button', { class: 'btn sm ghost danger', title: 'Убрать с рабочего стола', onclick: () => api.remove(inst.id) }, '🗑'))),
        h('div', { class: 'row', style: { gap: '18px' } },
          h('div', { class: 'seg' }, [['desktop', 'На столе'], ['normal', 'Как окно'], ['floating', 'Поверх всех']].map(([v, l]) =>
            h('button', { class: inst.level === v ? 'on' : '', onclick: () => api.update({ id: inst.id, level: v }) }, l))),
          slider('◐', 'opacity', 0.2, 1, 0.05, (v) => Math.round(v * 100) + '%'),
          slider('⤢', 'scale', 0.5, 2, 0.05, (v) => '×' + v.toFixed(2).replace(/0$/, ''))))),
    isOpen ? settingsForm(m.settings, settings, (key, value) => {
      settings[key] = value;
      upd({ settings: { ...(inst.settings || {}), [key]: value } });
      previewDesks.get(scope)?._emit({ ...settings });
    }) : null);
  return el;
}

/** Builds a form from a widget's settings schema. */
function settingsForm(schema, values, onChange) {
  return h('div', { class: 'settings-panel' }, schema.map((f) => {
    const v = values[f.key];
    let input;
    switch (f.type) {
      case 'select':
        input = h('select', { onchange: (e) => onChange(f.key, e.target.value) },
          (f.options || []).map((o) => { const [val, label] = Array.isArray(o) ? o : [o, o]; return h('option', { value: val, selected: String(val) === String(v) }, label); }));
        break;
      case 'range': {
        const fmt = (x) => (Number.isInteger(f.step ?? 1) ? String(x) : Number(x).toFixed(2));
        const out = h('span', {}, fmt(v));
        input = h('div', { class: 'rng' }, h('input', { type: 'range', min: f.min ?? 0, max: f.max ?? 100, step: f.step ?? 1, value: v,
          oninput: (e) => { out.textContent = fmt(e.target.value); onChange(f.key, +e.target.value); } }), out);
        break;
      }
      case 'color':
        input = h('input', { type: 'color', value: v || '#ffffff', oninput: (e) => onChange(f.key, e.target.value) });
        break;
      case 'toggle':
        input = h('label', { class: 'switch-row' }, h('input', { type: 'checkbox', checked: !!v, onchange: (e) => onChange(f.key, e.target.checked) }), h('i'));
        break;
      case 'number':
        input = h('input', { type: 'number', value: v, min: f.min, max: f.max, step: f.step, onchange: (e) => onChange(f.key, +e.target.value) });
        break;
      default:
        input = h('input', { type: 'text', value: v ?? '', placeholder: f.placeholder || '', onchange: (e) => onChange(f.key, e.target.value) });
    }
    return h('div', { class: 'field' }, h('label', {}, f.label || f.key), input);
  }));
}

function pageMine() {
  const head = pageHead('Мои виджеты', 'Виджеты, которые вы создали или импортировали.',
    h('button', { class: 'btn', onclick: () => api.openFolder() }, '📁  Папка'),
    h('button', { class: 'btn', onclick: () => api.importWidget() }, '⬇  Импорт'),
    h('button', { class: 'btn primary', onclick: () => { newEditor(); go('editor'); } }, '＋  Новый виджет'));
  if (!S.custom.length) {
    return h('div', {}, head, h('div', { class: 'empty' }, h('div', { class: 'big' }, '</>'), h('h3', {}, 'Здесь появятся ваши виджеты'),
      h('div', {}, 'Виджет — это обычная HTML-страница. Откройте редактор, выберите шаблон и смотрите результат в живом предпросмотре.'),
      h('div', { class: 'row' }, h('button', { class: 'btn primary', onclick: () => { newEditor(); go('editor'); } }, 'Открыть редактор'),
        h('button', { class: 'btn', onclick: () => go('docs') }, 'Как это работает?'))));
  }
  return h('div', {}, head, h('div', { class: 'grid' }, S.custom.map((def) => {
    const c = card(def);
    c.querySelector('.actions').append(h('button', { class: 'btn', title: 'Показать в папке', onclick: () => api.showInFolder(def.id) }, '📁'));
    c.querySelector('.actions .btn[title="Открыть копию в редакторе"]').onclick = () => { loadEditor(def, false); go('editor'); };
    return c;
  })));
}

// ---------------------------------------------------------------- editor
const ed = { id: null, name: 'Мой виджет', summary: '', icon: '✨', width: 280, height: 180, background: 'glass',
             cornerRadius: 22, html: TEMPLATES[0].html, settingsText: '[]', tab: 'html', saved: null, baseURL: null };
let cm = null;
let previewTimer = null;

function newEditor(t = TEMPLATES[0]) {
  Object.assign(ed, { id: null, name: t.id === 'starter' ? 'Мой виджет' : t.name, summary: '', icon: t.icon, width: t.width, height: t.height,
    background: 'glass', cornerRadius: 22, html: t.html, settingsText: JSON.stringify(t.settings || [], null, 2), saved: null, tab: 'html', baseURL: null });
}

function loadEditor(def, asCopy) {
  const m = def.manifest;
  Object.assign(ed, { id: asCopy ? null : def.id, name: asCopy ? m.name + ' (копия)' : m.name, summary: m.summary, icon: m.icon,
    width: m.width, height: m.height, background: m.background, cornerRadius: m.cornerRadius, html: def.html,
    settingsText: JSON.stringify(m.settings || [], null, 2), saved: asCopy ? null : def.html, tab: 'html',
    baseURL: asCopy && def.isBuiltIn ? def.folderURL : def.folderURL });
}

function stashEditor() { if (cm) ed[ed.tab === 'html' ? 'html' : 'settingsText'] = cm.getValue(); }

function parsedSchema() {
  try { const v = JSON.parse(ed.settingsText || '[]'); return Array.isArray(v) ? v : []; } catch { return null; }
}

function pageEditor() {
  const num = (key, min, max) => h('input', { type: 'number', min, max, value: ed[key], onchange: (e) => { ed[key] = Math.max(min, Math.min(max, +e.target.value || min)); updatePreview(true); } });
  return h('div', { class: 'editor' },
    h('div', { class: 'ed-head' },
      h('div', { class: 'top' },
        h('input', { class: 'ed-icon', value: ed.icon, maxlength: 4, title: 'Иконка (эмодзи)', oninput: (e) => { ed.icon = e.target.value; } }),
        h('div', { class: 'ed-name' },
          h('input', { value: ed.name, placeholder: 'Название', oninput: (e) => { ed.name = e.target.value; } }),
          h('input', { value: ed.summary, placeholder: 'Короткое описание (необязательно)', oninput: (e) => { ed.summary = e.target.value; } })),
        h('select', { class: 'btn', onchange: (e) => { const t = TEMPLATES.find((x) => x.id === e.target.value); if (t) applyTemplate(t); e.target.value = ''; } },
          h('option', { value: '' }, '🪄  Шаблоны'), TEMPLATES.map((t) => h('option', { value: t.id }, `${t.icon}  ${t.name}`))),
        h('button', { class: 'btn', onclick: () => saveEditor(false) }, '💾  Сохранить'),
        h('button', { class: 'btn primary', onclick: () => saveEditor(true) }, '＋  Сохранить и добавить')),
      h('div', { class: 'ed-props' },
        h('span', {}, 'Ширина ', num('width', 60, 1600)), h('span', {}, 'Высота ', num('height', 60, 1200)),
        h('span', {}, 'Фон ', h('span', { class: 'seg' }, [['glass', 'Стекло'], ['none', 'Прозрачный']].map(([v, l]) =>
          h('button', { class: ed.background === v ? 'on' : '', onclick: (e) => { ed.background = v; [...e.target.parentNode.children].forEach((b) => b.classList.toggle('on', b === e.target)); updatePreview(true); } }, l)))),
        h('span', { class: 'row' }, 'Скругление ', h('input', { type: 'range', min: 0, max: 200, value: ed.cornerRadius, oninput: (e) => { ed.cornerRadius = +e.target.value; e.target.nextSibling.textContent = ed.cornerRadius; updatePreview(true); } }), h('b', {}, ed.cornerRadius)))),
    h('div', { class: 'ed-split' },
      h('div', { class: 'ed-code' },
        h('div', { class: 'ed-tabs' },
          h('button', { class: ed.tab === 'html' ? 'on' : '', onclick: () => switchTab('html') }, 'index.html'),
          h('button', { class: ed.tab === 'settings' ? 'on' : '', onclick: () => switchTab('settings') }, '⚙ Параметры'),
          h('span', { class: 'hint' }, ed.tab === 'html' ? 'Ctrl+S — сохранить' : 'JSON-схема настроек: см. «Документация»')),
        h('div', { class: 'cm-host', id: 'cm-host' }),
        h('div', { class: 'ed-err', id: 'ed-err', style: { display: 'none' } })),
      h('div', { class: 'ed-preview', id: 'ed-preview' }, h('div', { class: 'wall w0' }),
        h('div', { class: 'bar' }, '👁  Живой предпросмотр', h('span', { id: 'ed-size', style: { opacity: .7 } }),
          h('button', { class: 'btn', title: 'Перезапустить', onclick: () => updatePreview(true) }, '↻')),
        h('div', { id: 'ed-frame' }),
        h('div', { class: 'tip' }, 'Правый клик по виджету на столе → «Инструменты разработчика»'))));
}

function mountEditor() {
  cm = CodeMirror($('#cm-host'), {
    value: ed.tab === 'html' ? ed.html : ed.settingsText,
    mode: ed.tab === 'html' ? 'htmlmixed' : { name: 'javascript', json: true },
    theme: 'material-darker', lineNumbers: true, tabSize: 2, indentUnit: 2, lineWrapping: false,
    autoCloseTags: true, autoCloseBrackets: true,
    extraKeys: { 'Ctrl-S': () => saveEditor(false), 'Cmd-S': () => saveEditor(false), Tab: (c) => c.replaceSelection('  ') },
  });
  cm.on('change', () => {
    stashEditor();
    clearTimeout(previewTimer);
    previewTimer = setTimeout(() => updatePreview(false), 450);
  });
  updatePreview(true);
}

function switchTab(tab) {
  stashEditor();
  ed.tab = tab;
  render();
}

function applyTemplate(t) {
  ed.html = t.html; ed.width = t.width; ed.height = t.height;
  if (t.settings) ed.settingsText = JSON.stringify(t.settings, null, 2);
  ed.tab = 'html';
  render();
}

let lastPreviewKey = '';
function updatePreview(force) {
  const host = $('#ed-frame');
  if (!host) return;
  const schema = parsedSchema();
  const err = $('#ed-err');
  err.style.display = schema ? 'none' : '';
  err.textContent = schema ? '' : '⚠ Ошибка в JSON параметров — проверьте запятые и кавычки';
  const box = $('#ed-preview').getBoundingClientRect();
  const manifest = { width: ed.width, height: ed.height, background: ed.background, cornerRadius: ed.cornerRadius };
  const key = [ed.html, ed.width, ed.height, ed.background, ed.cornerRadius, ed.settingsText, Math.round(box.width), Math.round(box.height)].join('§');
  if (!force && key === lastPreviewKey) return;
  lastPreviewKey = key;
  $('#ed-size').textContent = `${ed.width}×${ed.height}`;
  host.replaceChildren(widgetFrame({ manifest, html: ed.html, baseURL: ed.baseURL || S.baseCSSURL, scope: 'editor.' + (ed.id || 'draft'),
    settings: defaultsOf(schema || []), maxW: box.width - 48, maxH: box.height - 110, interactive: true, cache: false }));
}

async function saveEditor(addToDesktop) {
  stashEditor();
  const schema = parsedSchema();
  if (!schema) { toast('Исправьте JSON параметров перед сохранением'); return; }
  const manifest = { name: ed.name || 'Без названия', summary: ed.summary, icon: ed.icon || '✨', category: 'Мои',
    width: ed.width, height: ed.height, background: ed.background, cornerRadius: ed.cornerRadius, settings: schema };
  const id = await api.saveCustom({ id: ed.id, manifest, html: ed.html, addToDesktop });
  if (id) { ed.id = id; ed.saved = ed.html; const d = (await api.state()).custom.find((x) => x.id === id); if (d) ed.baseURL = d.folderURL; }
}

// ---------------------------------------------------------------- winter
function pageWinter() {
  const w = S.settings.winter;
  const set = (patch) => { lastLocalEdit = Date.now(); Object.assign(w, patch); api.setWinter(patch); };
  const sw = (key) => h('label', { class: 'switch-row' }, h('input', { type: 'checkbox', checked: w[key], onchange: (e) => { set({ [key]: e.target.checked }); e.target.closest('.wcard')?.classList.toggle('off', !e.target.checked); } }), h('i'));
  const rng = (label, key, min, max, step, fmt) => h('div', { class: 'field' }, h('label', {}, label), h('div', { class: 'rng' },
    h('input', { type: 'range', min, max, step, value: w[key], oninput: (e) => { set({ [key]: +e.target.value }); e.target.nextSibling.textContent = fmt(+e.target.value); } }), h('span', {}, fmt(w[key]))));
  const wcard = (key, icon, title, text, ...extra) => h('div', { class: 'wcard ' + (w[key] ? '' : 'off') },
    h('div', { class: 'h' }, h('span', { class: 'i' }, icon), title, sw(key)), h('p', {}, text), ...extra);
  const canvas = h('canvas', { class: 'snowfx' });
  const isLinux = S.platform === 'linux';
  const hero = h('div', { class: 'hero' }, h('div', { class: 'wall winter' }), canvas,
    h('div', {}, h('h2', {}, '❄️ Зимний режим'),
      h('p', {}, 'Снег поверх экрана, сугробы на окнах и панели задач, сосульки и новогодняя гирлянда.'),
      h('label', { class: 'switch-row', style: { justifyContent: 'flex-start', fontWeight: 600 } },
        h('input', { type: 'checkbox', checked: w.enabled, onchange: (e) => { set({ enabled: e.target.checked }); $('#wgrid').classList.toggle('disabled', !e.target.checked); } }), h('i'),
        h('span', {}, 'Включить'))));
  requestAnimationFrame(() => snowCanvas(canvas));
  return h('div', {}, hero, h('div', { class: 'wgrid ' + (w.enabled ? '' : 'disabled'), id: 'wgrid' },
    wcard('snowfall', '❄', 'Снегопад', 'Снежинки падают поверх всех окон, клики проходят сквозь снег.',
      rng('Интенсивность', 'intensity', 0.05, 1, 0.05, (v) => Math.round(v * 100) + '%'),
      rng('Ветер', 'wind', -1, 1, 0.05, (v) => (v < -0.05 ? '← ' + Math.round(-v * 100) : v > 0.05 ? Math.round(v * 100) + ' →' : 'штиль')),
      h('div', { class: 'field' }, h('label', {}, 'Крупные снежинки'), h('label', { class: 'switch-row' }, h('input', { type: 'checkbox', checked: w.bigFlakes, onchange: (e) => set({ bigFlakes: e.target.checked }) }), h('i')))),
    wcard('drifts', '🪟', 'Сугробы на окнах', isLinux
      ? 'Снег копится на верхних краях окон и виджетов (X11; нужен wmctrl). Сдвиньте окно — снег осыпется.'
      : 'Снег копится на верхних краях окон и виджетов. Сдвиньте окно — снег осыпется.',
      rng('Скорость накопления', 'growth', 0.2, 4, 0.1, (v) => '×' + v.toFixed(1)),
      h('div', {}, h('button', { class: 'btn', onclick: () => api.shake() }, '💨  Стряхнуть весь снег'))),
    wcard('taskbar', '▭', isLinux ? 'Снег на панели' : 'Снег на панели задач', 'Сугроб на верхнем крае панели задач, если она внизу экрана.'),
    wcard('icicles', '🧊', 'Сосульки', 'Свисают с подросших сугробов.'),
    wcard('garland', '💡', 'Гирлянда', 'Мигающие огоньки вдоль верхнего края экрана на всех мониторах.')));
}

function snowCanvas(c) {
  const g = c.getContext('2d');
  const flakes = Array.from({ length: 140 }, () => ({ x: Math.random(), y: Math.random(), s: 0.05 + Math.random() * 0.12, r: 1 + Math.random() * 2.5, p: Math.random() * 6 }));
  const step = (t) => {
    if (!c.isConnected) return;
    const w = (c.width = c.clientWidth * devicePixelRatio), hh = (c.height = c.clientHeight * devicePixelRatio);
    g.fillStyle = '#fff';
    const wind = S.settings.winter.wind, n = Math.round(flakes.length * Math.max(0.2, S.settings.winter.enabled ? S.settings.winter.intensity : 0.25));
    for (const f of flakes.slice(0, n)) {
      const y = (f.y + (t / 1000) * f.s) % 1;
      let x = (f.x + wind * 0.15 * y + 0.01 * Math.sin(t / 700 + f.p * 10)) % 1; if (x < 0) x += 1;
      g.globalAlpha = 0.5 + f.r / 7;
      g.beginPath(); g.arc(x * w, y * hh, f.r * devicePixelRatio, 0, 7); g.fill();
    }
    requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

// ---------------------------------------------------------------- docs
function pageDocs() {
  const panel = (title, ...kids) => h('div', { class: 'panel' }, h('h3', {}, title), ...kids);
  const pre = (t) => h('pre', { class: 'code' }, t);
  const api_ = (sig, d) => h('div', { class: 'api' }, h('code', {}, sig), h('div', {}, d));
  const tip = (i, t) => h('div', { class: 'tip-row' }, h('span', {}, i), h('span', {}, t));
  return h('div', { style: { maxWidth: '880px' } },
    pageHead('Как писать виджеты', 'Виджет — это обычная веб-страница, которая живёт на рабочем столе.'),
    panel('1. Структура',
      h('p', {}, 'Каждый виджет — это папка с файлом index.html и описанием widget.json. Рядом можно класть картинки, шрифты, CSS и JS.'),
      pre(`${S.widgetsDir}\n  └── my-widget/\n      ├── index.html\n      ├── widget.json\n      └── logo.png`),
      h('button', { class: 'btn', onclick: () => api.openFolder() }, '📁  Открыть папку виджетов')),
    panel('2. widget.json',
      pre(`{\n  "name": "Мой виджет",\n  "summary": "Короткое описание",\n  "icon": "✨",\n  "width": 280,\n  "height": 180,\n  "background": "glass",     // "glass" — полупрозрачная панель, "none" — без фона\n  "cornerRadius": 22,\n  "settings": [ … ]          // необязательно, см. ниже\n}`)),
    panel('3. Настройки виджета',
      h('p', {}, 'Опишите параметры в "settings" (или на вкладке «⚙ Параметры» в редакторе) — в разделе «На рабочем столе» появится кнопка «Настроить» с формой. Значения приходят в desk.settings, изменения — в desk.onSettings().'),
      pre(`"settings": [\n  { "key": "font",  "type": "select", "label": "Шрифт", "default": "Michroma",\n    "options": [["Michroma", "Michroma"], ["Montserrat", "Montserrat"]] },\n  { "key": "size",  "type": "range",  "label": "Размер", "default": 64, "min": 20, "max": 160, "step": 1 },\n  { "key": "color", "type": "color",  "label": "Цвет",   "default": "#ffffff" },\n  { "key": "glow",  "type": "toggle", "label": "Свечение", "default": true },\n  { "key": "city",  "type": "text",   "label": "Город",  "default": "Москва" }\n]`),
      pre(`function apply(s) {\n  title.style.fontFamily = s.font;\n  title.style.fontSize = s.size + 'px';\n}\napply(desk.settings);\ndesk.onSettings(apply);`)),
    panel('4. JavaScript API',
      api_('await desk.system()', 'cpu (%), memory {used, total, percent}, disk {used, total, free, percent}, battery {percent, charging} или null, uptime, host, os, cores.'),
      api_('desk.settings / desk.onSettings(cb)', 'Текущие настройки экземпляра и подписка на их изменение.'),
      api_('await desk.storage.get(key, fallback) / desk.storage.set(key, value)', 'Сохранение данных экземпляра между запусками.'),
      api_('desk.open(url)', 'Открыть ссылку в браузере. Обычные <a href> тоже открываются в браузере.'),
      api_('desk.instanceId', 'Уникальный ID экземпляра на рабочем столе.')),
    panel('5. Советы',
      tip('✥', 'Перемещение: зажмите Ctrl и тяните виджет, или включите «Перемещение» на боковой панели.'),
      tip('⊞', 'Выравнивание: виджет прилипает к краям, центрам и отступам других виджетов и к краям экрана — розовые линии показывают привязку. Alt — двигать свободно.'),
      tip('🖱', 'Правый клик по виджету — меню: настроить, закрепить, слой, редактировать, инструменты разработчика.'),
      tip('🌐', 'fetch() работает с API, которые разрешают CORS (например, open-meteo.com).'),
      S.platform === 'linux' ? tip('🐧', 'Linux: для слоя «На столе» и сугробов на окнах нужен X11 и пакет wmctrl. На Wayland виджеты работают как обычные окна.') : null,
      S.platform === 'win32' ? tip('🪟', 'Windows: «Свернуть все окна» (Win+D) временно прячет и виджеты — это ограничение системы.') : null));
}

// ---------------------------------------------------------------- boot
$('#sw-layout').onchange = (e) => api.setSetting('layoutMode', e.target.checked);
$('#sw-snap').onchange = (e) => api.setSetting('snapping', e.target.checked);
$('#sw-hidden').onchange = (e) => api.setSetting('hidden', e.target.checked);
api.onState((s) => { S = s; softRender(); });
api.onToast(toast);
api.onNavigate((n) => {
  if (n.newWidget) newEditor();
  if (n.editId) { const d = defById(n.editId); if (d) loadEditor(d, n.asCopy); }
  if (n.configure) openSettings.add(n.configure);
  go(n.route || 'gallery');
  if (n.configure) setTimeout(() => document.getElementById('inst-' + n.configure)?.scrollIntoView({ behavior: 'smooth', block: 'center' }), 50);
});
window.addEventListener('resize', () => { if (route === 'editor') { clearTimeout(previewTimer); previewTimer = setTimeout(() => updatePreview(false), 150); } });
if (navigator.platform.startsWith('Win')) document.body.classList.add('win');
api.state().then((s) => { S = s; render(); });
