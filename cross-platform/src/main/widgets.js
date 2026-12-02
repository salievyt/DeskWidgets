'use strict';
const { BrowserWindow, Menu, screen, shell } = require('electron');
const path = require('path');
const platform = require('./platform');

const PRELOAD = path.join(__dirname, '..', 'preload', 'widget.js');
const GUIDES_HTML = path.join(__dirname, '..', 'renderer', 'overlay', 'guides.html');
const OVERLAY_PRELOAD = path.join(__dirname, '..', 'preload', 'overlay.js');

function safeOpen(url) {
  if (/^(https?|mailto):/i.test(url)) shell.openExternal(url);
}

/** Owns every widget window on the desktop. */
class WidgetManager {
  constructor(store, hooks) {
    this.store = store;
    this.hooks = hooks; // { changed(), edit(def, asCopy) }
    this.windows = new Map(); // instanceId -> BrowserWindow
    this.drag = null;
    this.guides = new Map(); // displayId -> BrowserWindow
  }

  boot() { this.store.instances.forEach((i) => this.spawn(i)); }

  frameFor(inst, def) {
    return {
      x: Math.round(inst.x), y: Math.round(inst.y),
      width: Math.round(def.manifest.width * inst.scale),
      height: Math.round(def.manifest.height * inst.scale),
    };
  }

  ensureOnScreen(inst, def) {
    const f = this.frameFor(inst, def);
    const visible = screen.getAllDisplays().some((d) => {
      const b = d.bounds;
      return f.x < b.x + b.width && f.x + f.width > b.x && f.y < b.y + b.height && f.y + f.height > b.y;
    });
    if (!visible) {
      const wa = screen.getPrimaryDisplay().workArea;
      inst.x = wa.x + (wa.width - f.width) / 2;
      inst.y = wa.y + (wa.height - f.height) / 2;
    }
  }

  spawn(inst) {
    const def = this.store.definition(inst.widgetId);
    if (!def) return;
    this.ensureOnScreen(inst, def);
    const m = def.manifest;
    const win = new BrowserWindow({
      ...this.frameFor(inst, def),
      frame: false, transparent: true, resizable: false, maximizable: false, minimizable: false,
      fullscreenable: false, skipTaskbar: true, hasShadow: false, show: false,
      backgroundColor: '#00000000', title: 'DeskWidgets — ' + m.name,
      webPreferences: {
        preload: PRELOAD, contextIsolation: true, sandbox: true, backgroundThrottling: false,
      },
    });
    win.instanceId = inst.id;
    win.setMenu(null);
    win.on('page-title-updated', (e) => e.preventDefault());
    win.webContents.setWindowOpenHandler(({ url }) => { safeOpen(url); return { action: 'deny' }; });
    win.webContents.on('will-navigate', (e, url) => { e.preventDefault(); safeOpen(url); });
    win.webContents.on('did-finish-load', () => {
      const cur = this.store.instances.find((i) => i.id === inst.id);
      if (cur) win.webContents.setZoomFactor(cur.scale);
      this.pushState(win);
    });
    win.once('ready-to-show', () => {
      if (!this.store.settings.hidden) win.showInactive();
      this.applyLevel(win, inst);
    });
    win.on('focus', () => {
      const cur = this.store.instances.find((i) => i.id === inst.id);
      if (cur && cur.level === 'desktop') setTimeout(() => platform.sendToBottom(win), 0);
    });
    win.on('moved', () => {
      if (this.drag && this.drag.win === win) return;
      this.savePosition(win);
    });
    win.loadFile(path.join(def.folder, 'index.html'));
    this.windows.set(inst.id, win);
  }

  /** Data the widget preload asks for synchronously at startup. */
  initFor(webContents) {
    const win = [...this.windows.values()].find((w) => !w.isDestroyed() && w.webContents === webContents);
    const inst = win && this.store.instances.find((i) => i.id === win.instanceId);
    const def = inst && this.store.definition(inst.widgetId);
    if (!def) return { scope: 'unknown', settings: {}, glass: false, radius: 0 };
    return { scope: inst.id, settings: effectiveSettings(inst, def), glass: def.manifest.background === 'glass',
             radius: def.manifest.cornerRadius };
  }

  applyLevel(win, inst) {
    if (inst.level === 'floating') {
      win.setAlwaysOnTop(true, 'floating');
      platform.undoBottom(win);
    } else {
      win.setAlwaysOnTop(false);
      if (inst.level === 'desktop') platform.sendToBottom(win);
      else platform.undoBottom(win);
    }
    win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: false });
  }

  pushState(win) {
    const inst = this.store.instances.find((i) => i.id === win.instanceId);
    const def = inst && this.store.definition(inst.widgetId);
    if (!inst || !def || win.isDestroyed()) return;
    win.webContents.send('widget:state', {
      layoutMode: this.store.settings.layoutMode, locked: inst.locked, name: def.manifest.name,
      radius: def.manifest.cornerRadius * inst.scale,
    });
  }

  pushAll() { this.windows.forEach((w) => this.pushState(w)); }

  savePosition(win) {
    const inst = this.store.instances.find((i) => i.id === win.instanceId);
    if (!inst || win.isDestroyed()) return;
    const b = win.getBounds();
    inst.x = b.x; inst.y = b.y;
    this.store.saveInstances();
  }

  // ------------------------------------------------------------ instances
  add(defId) {
    const def = this.store.definition(defId);
    if (!def) return;
    const wa = screen.getDisplayNearestPoint(screen.getCursorScreenPoint()).workArea;
    const r = (n) => (Math.random() - 0.5) * n;
    const inst = {
      id: require('crypto').randomUUID(), widgetId: def.id,
      x: Math.round(wa.x + (wa.width - def.manifest.width) / 2 + r(360)),
      y: Math.round(wa.y + (wa.height - def.manifest.height) / 2 + r(280)),
      opacity: 1, level: 'desktop', locked: false, scale: 1,
    };
    this.store.instances.push(inst);
    this.store.saveInstances();
    if (this.store.settings.hidden) this.setHidden(false);
    this.spawn(inst);
    this.hooks.changed(`«${def.manifest.name}» добавлен на рабочий стол`);
  }

  update(patch) {
    const inst = this.store.instances.find((i) => i.id === patch.id);
    if (!inst) return;
    Object.assign(inst, patch);
    this.store.saveInstances();
    const win = this.windows.get(inst.id);
    const def = this.store.definition(inst.widgetId);
    if (win && def && 'settings' in patch) {
      win.webContents.send('widget:settings', effectiveSettings(inst, def));
      if (Object.keys(patch).length === 2) return; // only settings changed: no relayout needed
    }
    if (win && def) {
      win.setBounds(this.frameFor(inst, def));
      win.setOpacity(inst.opacity);
      win.webContents.setZoomFactor(inst.scale);
      this.applyLevel(win, inst);
      this.pushState(win);
    }
    this.hooks.changed();
  }

  remove(id) {
    const win = this.windows.get(id);
    if (win && !win.isDestroyed()) win.destroy();
    this.windows.delete(id);
    this.store.instances = this.store.instances.filter((i) => i.id !== id);
    this.store.storageClear(id);
    this.store.saveInstances();
    this.hooks.changed();
  }

  removeAll() { [...this.store.instances].forEach((i) => this.remove(i.id)); }

  reload(id) { this.windows.get(id)?.webContents.reload(); }

  reveal(id) {
    const win = this.windows.get(id);
    if (!win) return;
    if (this.store.settings.hidden) this.setHidden(false);
    win.showInactive();
    win.webContents.send('widget:blink');
  }

  /** Re-create windows after a definition changed (size / background / html). */
  refreshDefinition(defId) {
    for (const inst of this.store.instances.filter((i) => i.widgetId === defId)) {
      const win = this.windows.get(inst.id);
      if (win && !win.isDestroyed()) win.destroy();
      this.windows.delete(inst.id);
      this.spawn(inst);
    }
  }

  removeDefinition(defId) {
    this.store.instances.filter((i) => i.widgetId === defId).forEach((i) => this.remove(i.id));
  }

  setHidden(hidden) {
    this.store.settings.hidden = hidden;
    this.store.saveSettings();
    this.windows.forEach((w) => (hidden ? w.hide() : w.showInactive()));
    if (!hidden) this.store.instances.forEach((i) => {
      const w = this.windows.get(i.id);
      if (w && i.level === 'desktop') platform.sendToBottom(w);
    });
    this.hooks.changed();
  }

  setLayoutMode(on) {
    this.store.settings.layoutMode = on;
    this.pushAll();
    this.hooks.changed();
  }

  handles() { return [...this.windows.values()].filter((w) => !w.isDestroyed()).map((w) => platform.handleOf(w)); }

  // ------------------------------------------------------------ context menu
  menu(win) {
    const inst = this.store.instances.find((i) => i.id === win.instanceId);
    const def = inst && this.store.definition(inst.widgetId);
    if (!inst || !def) return;
    const levels = [['desktop', 'На столе (под окнами)'], ['normal', 'Как обычное окно'], ['floating', 'Поверх всех окон']];
    Menu.buildFromTemplate([
      { label: def.manifest.name, enabled: false },
      { type: 'separator' },
      { label: 'Перезагрузить', click: () => this.reload(inst.id) },
      { label: inst.locked ? 'Открепить' : 'Закрепить на месте', click: () => this.update({ id: inst.id, locked: !inst.locked }) },
      { label: 'Расположение', submenu: levels.map(([v, l]) => ({ label: l, type: 'radio', checked: inst.level === v,
          click: () => this.update({ id: inst.id, level: v }) })) },
      ...(def.manifest.settings.length ? [{ label: 'Настроить…', click: () => this.hooks.configure(inst.id) }] : []),
      { label: def.isBuiltIn ? 'Открыть копию в редакторе' : 'Редактировать', click: () => this.hooks.edit(def, def.isBuiltIn) },
      { label: 'Инструменты разработчика', click: () => win.webContents.openDevTools({ mode: 'detach' }) },
      { type: 'separator' },
      { label: 'Убрать с рабочего стола', click: () => this.remove(inst.id) },
    ]).popup({ window: win });
  }

  // ------------------------------------------------------------ drag + snapping
  startDrag(win) {
    const inst = this.store.instances.find((i) => i.id === win.instanceId);
    if (!inst || inst.locked) return;
    this.endDrag();
    const start = screen.getCursorScreenPoint();
    const b = win.getBounds();
    const others = [...this.windows.values()]
      .filter((w) => w !== win && !w.isDestroyed() && w.isVisible())
      .map((w) => w.getBounds());
    const d = { win, start, b, others, alt: false, sawDown: false };
    d.timer = setInterval(() => this.dragStep(d), 16);
    this.drag = d;
  }

  dragStep(d) {
    if (d.win.isDestroyed()) return this.endDrag();
    const down = platform.isMouseDown();
    if (down === true) d.sawDown = true;
    if (down === false && d.sawDown) return this.endDrag();
    const m = screen.getCursorScreenPoint();
    const f = { x: d.b.x + m.x - d.start.x, y: d.b.y + m.y - d.start.y, width: d.b.width, height: d.b.height };
    const display = screen.getDisplayNearestPoint(m);
    let lines = [];
    if (this.store.settings.snapping && !d.alt) lines = snap(f, d.others, display.workArea);
    d.win.setBounds({ x: Math.round(f.x), y: Math.round(f.y), width: d.b.width, height: d.b.height });
    this.showGuides(display, lines, f);
  }

  endDrag() {
    const d = this.drag;
    if (!d) return;
    clearInterval(d.timer);
    this.drag = null;
    this.guides.forEach((g) => { if (!g.isDestroyed()) g.webContents.send('guides', { lines: [], frame: null }); g.hide(); });
    this.savePosition(d.win);
  }

  setDragAlt(win, alt) { if (this.drag && this.drag.win === win) this.drag.alt = alt; }

  showGuides(display, lines, frame) {
    let g = this.guides.get(display.id);
    if (!g || g.isDestroyed()) {
      g = new BrowserWindow({
        ...display.bounds, frame: false, transparent: true, focusable: false, skipTaskbar: true,
        hasShadow: false, resizable: false, show: false, backgroundColor: '#00000000',
        webPreferences: { preload: OVERLAY_PRELOAD, contextIsolation: true, sandbox: true },
      });
      g.setIgnoreMouseEvents(true);
      g.setAlwaysOnTop(true, 'screen-saver');
      g.loadFile(GUIDES_HTML);
      this.guides.set(display.id, g);
    }
    this.guides.forEach((o, id) => { if (id !== display.id && o.isVisible()) o.hide(); });
    if (!g.isVisible()) g.showInactive();
    const ox = display.bounds.x, oy = display.bounds.y;
    g.webContents.send('guides', {
      lines: lines.map((l) => ({ ...l, pos: l.pos - (l.vertical ? ox : oy), from: l.from - (l.vertical ? oy : ox), to: l.to - (l.vertical ? oy : ox) })),
      frame: { x: frame.x - ox, y: frame.y - oy, width: frame.width, height: frame.height },
    });
  }
}

function effectiveSettings(inst, def) {
  const out = {};
  for (const f of def.manifest.settings || []) if (f && f.key) out[f.key] = f.default;
  return Object.assign(out, inst.settings || {});
}

// ------------------------------------------------------------ snapping math
const THRESHOLD = 8, GAP = 12, MARGIN = 16;

function bestSnap(f, others, wa, vertical) {
  const lo = vertical ? f.x : f.y;
  const size = vertical ? f.width : f.height;
  const mine = [lo, lo + size / 2, lo + size];
  let best = null;
  const consider = (target, value, span) => {
    const delta = target - value;
    if (Math.abs(delta) > THRESHOLD || (best && Math.abs(delta) >= Math.abs(best.delta))) return;
    best = { delta, guide: span ? { pos: target, from: span[0], to: span[1] } : null };
  };
  for (const o of others) {
    const olo = vertical ? o.x : o.y, osz = vertical ? o.width : o.height;
    const span = vertical ? [o.y, o.y + o.height] : [o.x, o.x + o.width];
    for (const t of [olo, olo + osz / 2, olo + osz]) for (const v of mine) consider(t, v, span);
    consider(olo + osz + GAP, mine[0], null);
    consider(olo - GAP, mine[2], null);
  }
  const wlo = vertical ? wa.x : wa.y, wsz = vertical ? wa.width : wa.height;
  consider(wlo + MARGIN, mine[0], null);
  consider(wlo + wsz - MARGIN, mine[2], null);
  consider(wlo + wsz / 2, mine[1], vertical ? [wa.y, wa.y + wa.height] : [wa.x, wa.x + wa.width]);
  return best;
}

/** Mutates f; returns guide lines. */
function snap(f, others, wa) {
  const lines = [];
  const sx = bestSnap(f, others, wa, true);
  if (sx) { f.x += sx.delta; if (sx.guide) lines.push({ vertical: true, ...sx.guide }); }
  const sy = bestSnap(f, others, wa, false);
  if (sy) { f.y += sy.delta; if (sy.guide) lines.push({ vertical: false, ...sy.guide }); }
  return lines.map((l) => l.vertical
    ? { ...l, from: Math.min(l.from, f.y), to: Math.max(l.to, f.y + f.height) }
    : { ...l, from: Math.min(l.from, f.x), to: Math.max(l.to, f.x + f.width) });
}

module.exports = { WidgetManager, snap, safeOpen };
