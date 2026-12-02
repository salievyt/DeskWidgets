'use strict';
const { app } = require('electron');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const BUILTIN_DIR = path.join(__dirname, '..', 'widgets');
const ICONS = {
  'clock.fill': '🕐', 'clock.circle.fill': '🕰️', 'globe': '🌍', 'calendar': '📅', 'cloud.sun.fill': '⛅',
  'cpu': '📊', 'quote.opening': '💬', 'note.text': '📝', 'checklist': '✅', 'timer': '🍅',
  'hourglass': '⏳', 'chart.bar.fill': '📈', 'sparkles': '✨', 'textformat': '🔤',
};

function readJSON(file, fallback) {
  try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch { return fallback; }
}

function writeJSON(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = file + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(data, null, 2));
  fs.renameSync(tmp, file);
}

function normalizeManifest(m, id) {
  return {
    id,
    name: m.name || 'Без названия',
    summary: m.summary || '',
    icon: ICONS[m.icon] || m.icon || '✨',
    category: m.category || 'Мои',
    width: Number(m.width) || 280,
    height: Number(m.height) || 180,
    background: m.background === 'none' ? 'none' : 'glass',
    cornerRadius: m.cornerRadius ?? 22,
    settings: Array.isArray(m.settings) ? m.settings : [],
  };
}

class Store {
  constructor() {
    this.dir = app.getPath('userData');
    this.widgetsDir = path.join(this.dir, 'widgets');
    this.instancesFile = path.join(this.dir, 'instances.json');
    this.storageFile = path.join(this.dir, 'storage.json');
    this.settingsFile = path.join(this.dir, 'settings.json');
    fs.mkdirSync(this.widgetsDir, { recursive: true });

    this.builtIns = this.loadBuiltIns();
    this.custom = [];
    this.loadCustom();
    this.instances = readJSON(this.instancesFile, []).filter((i) => this.definition(i.widgetId));
    this.storage = readJSON(this.storageFile, {});
    this.settings = Object.assign({
      snapping: true,
      layoutMode: false,
      hidden: false,
      winter: { enabled: false, snowfall: true, intensity: 0.5, wind: 0.15, bigFlakes: true,
                drifts: true, taskbar: true, icicles: true, garland: true, growth: 1 },
    }, readJSON(this.settingsFile, {}));
    this.settings.layoutMode = false;
    this.saveTimer = null;
  }

  loadBuiltIns() {
    const order = readJSON(path.join(BUILTIN_DIR, 'order.json'), []);
    return order.map((id) => {
      const folder = path.join(BUILTIN_DIR, id);
      const m = normalizeManifest(readJSON(path.join(folder, 'widget.json'), {}), 'builtin.' + id);
      return { manifest: m, id: m.id, folder, isBuiltIn: true,
               html: fs.readFileSync(path.join(folder, 'index.html'), 'utf8') };
    });
  }

  loadCustom() {
    const out = [];
    for (const name of fs.readdirSync(this.widgetsDir)) {
      const folder = path.join(this.widgetsDir, name);
      const index = path.join(folder, 'index.html');
      if (!fs.existsSync(index)) continue;
      const m = normalizeManifest(readJSON(path.join(folder, 'widget.json'), { name }), 'user.' + name);
      out.push({ manifest: m, id: m.id, folder, isBuiltIn: false, html: fs.readFileSync(index, 'utf8') });
    }
    out.sort((a, b) => a.manifest.name.localeCompare(b.manifest.name, 'ru'));
    this.custom = out;
  }

  get all() { return [...this.builtIns, ...this.custom]; }
  definition(id) { return this.all.find((d) => d.id === id); }

  saveInstances() { writeJSON(this.instancesFile, this.instances); }
  saveSettings() { writeJSON(this.settingsFile, this.settings); }

  // Per-instance key/value storage used by desk.storage.
  storageGet(scope, key) { return this.storage[scope]?.[key] ?? null; }
  storageSet(scope, key, value) {
    if (!this.storage[scope]) this.storage[scope] = {};
    if (value === undefined || value === null) delete this.storage[scope][key];
    else this.storage[scope][key] = value;
    clearTimeout(this.saveTimer);
    this.saveTimer = setTimeout(() => writeJSON(this.storageFile, this.storage), 300);
  }
  storageClear(scope) { delete this.storage[scope]; writeJSON(this.storageFile, this.storage); }
  flush() { clearTimeout(this.saveTimer); writeJSON(this.storageFile, this.storage); }

  static slug(name) {
    const map = { а:'a',б:'b',в:'v',г:'g',д:'d',е:'e',ё:'e',ж:'zh',з:'z',и:'i',й:'y',к:'k',л:'l',м:'m',н:'n',о:'o',п:'p',р:'r',
      с:'s',т:'t',у:'u',ф:'f',х:'h',ц:'c',ч:'ch',ш:'sh',щ:'sch',ъ:'',ы:'y',ь:'',э:'e',ю:'yu',я:'ya' };
    const latin = [...String(name).toLowerCase()].map((c) => map[c] ?? c).join('');
    const base = latin.replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 24) || 'widget';
    return base + '-' + crypto.randomBytes(2).toString('hex');
  }

  saveCustom({ id, manifest, html }) {
    const folderName = id && id.startsWith('user.') ? id.slice(5) : Store.slug(manifest.name);
    const folder = path.join(this.widgetsDir, folderName);
    fs.mkdirSync(folder, { recursive: true });
    const m = { ...manifest };
    delete m.id;
    writeJSON(path.join(folder, 'widget.json'), m);
    fs.writeFileSync(path.join(folder, 'index.html'), html);
    this.loadCustom();
    return this.definition('user.' + folderName);
  }

  deleteCustom(id) {
    const def = this.definition(id);
    if (!def || def.isBuiltIn) return;
    fs.rmSync(def.folder, { recursive: true, force: true });
    this.loadCustom();
  }

  importPath(src) {
    const stat = fs.statSync(src);
    const base = path.basename(src, path.extname(src));
    const dest = path.join(this.widgetsDir, Store.slug(base));
    if (stat.isDirectory()) {
      if (!fs.existsSync(path.join(src, 'index.html'))) throw new Error('В папке нет index.html');
      fs.cpSync(src, dest, { recursive: true });
    } else {
      fs.mkdirSync(dest, { recursive: true });
      fs.copyFileSync(src, path.join(dest, 'index.html'));
    }
    this.loadCustom();
  }
}

module.exports = { Store, BUILTIN_DIR };
