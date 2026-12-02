'use strict';
const { BrowserWindow, screen } = require('electron');
const path = require('path');
const platform = require('./platform');

const HTML = path.join(__dirname, '..', 'renderer', 'overlay', 'winter.html');
const PRELOAD = path.join(__dirname, '..', 'preload', 'overlay.js');

/** Winter mode: snowfall, drifts on window tops and the taskbar, icicles and a garland. */
class Winter {
  constructor(store, widgets) {
    this.store = store;
    this.widgets = widgets;
    this.overlays = new Map(); // displayId -> { win, display }
    this.piles = new Map();
    this.timer = null;
    this.last = Date.now();
    const rebuild = () => { if (this.cfg.enabled) { this.teardown(); this.refresh(); } };
    screen.on('display-added', rebuild);
    screen.on('display-removed', rebuild);
    screen.on('display-metrics-changed', rebuild);
  }

  get cfg() { return this.store.settings.winter; }

  set(patch) {
    Object.assign(this.cfg, patch);
    this.store.saveSettings();
    this.refresh();
  }

  refresh() {
    if (!this.cfg.enabled) return this.teardown();
    for (const display of screen.getAllDisplays()) {
      if (this.overlays.has(display.id)) continue;
      const win = new BrowserWindow({
        ...display.bounds, frame: false, transparent: true, focusable: false, skipTaskbar: true,
        hasShadow: false, resizable: false, show: false, enableLargerThanScreen: true,
        backgroundColor: '#00000000', title: 'DeskWidgets snow',
        webPreferences: { preload: PRELOAD, contextIsolation: true, sandbox: true, backgroundThrottling: false },
      });
      win.setIgnoreMouseEvents(true);
      win.setAlwaysOnTop(true, 'screen-saver');
      win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
      win.loadFile(HTML);
      win.once('ready-to-show', () => { win.showInactive(); this.sendConfig(); });
      this.overlays.set(display.id, { win, display });
    }
    this.sendConfig();
    const needTimer = this.cfg.drifts || this.cfg.taskbar;
    if (needTimer && !this.timer) {
      this.last = Date.now();
      this.timer = setInterval(() => this.tick(), 125);
    } else if (!needTimer && this.timer) {
      clearInterval(this.timer); this.timer = null; this.piles.clear();
    }
    this.tick();
  }

  sendConfig() {
    for (const { win, display } of this.overlays.values()) {
      if (win.isDestroyed()) continue;
      const topInset = display.workArea.y - display.bounds.y; // top panel (GNOME, KDE)
      win.webContents.send('winter:config', { ...this.cfg, garlandTop: topInset });
    }
  }

  teardown() {
    clearInterval(this.timer); this.timer = null;
    this.overlays.forEach(({ win }) => { if (!win.isDestroyed()) win.destroy(); });
    this.overlays.clear();
    this.piles.clear();
  }

  shake() {
    const bursts = [];
    for (const p of this.piles.values()) if (p.h > 2) { bursts.push({ rect: p.rect, h: p.h }); p.h = 0; }
    this.emitBursts(bursts);
    this.tick();
  }

  collectTargets() {
    const t = [];
    if (this.cfg.taskbar) {
      for (const d of screen.getAllDisplays()) {
        const bottom = d.bounds.y + d.bounds.height, waBottom = d.workArea.y + d.workArea.height;
        if (bottom - waBottom > 20) {
          t.push({ id: 'tb' + d.id, rect: { x: d.bounds.x, y: waBottom, width: d.bounds.width, height: bottom - waBottom },
                   occluder: false, max: 16 });
        }
      }
    }
    if (!this.cfg.drifts) return t;
    const insts = this.store.instances;
    const widgetEntries = [...this.widgets.windows.entries()]
      .filter(([, w]) => !w.isDestroyed() && w.isVisible())
      .map(([id, w]) => ({ id: 'w' + id, rect: w.getBounds(), level: insts.find((i) => i.id === id)?.level }));

    // Floating widgets are above everything.
    for (const w of widgetEntries.filter((e) => e.level === 'floating')) t.push({ ...w, occluder: true, max: 12 });
    const exclude = new Set([
      ...this.widgets.handles(),
      ...[...this.overlays.values()].map((o) => platform.handleOf(o.win)),
      ...[...this.widgets.guides.values()].filter((g) => !g.isDestroyed()).map((g) => platform.handleOf(g)),
    ]);
    for (const w of platform.listWindows(exclude)) t.push({ id: w.id, rect: w.rect, occluder: true, max: 13 });
    for (const w of widgetEntries.filter((e) => e.level !== 'floating')) t.push({ ...w, occluder: false, max: 12 });
    return t;
  }

  tick() {
    if (!this.cfg.enabled || this.overlays.size === 0) return;
    const now = Date.now();
    const dt = Math.min(0.5, (now - this.last) / 1000);
    this.last = now;
    const rate = this.cfg.snowfall ? 0.35 * this.cfg.growth * (0.4 + this.cfg.intensity) : 0;
    const targets = this.collectTargets();
    const seen = new Set();
    const caps = new Map([...this.overlays.keys()].map((k) => [k, []]));
    const bursts = [];

    targets.forEach((t, i) => {
      seen.add(t.id);
      let p = this.piles.get(t.id);
      if (!p) { p = { rect: t.rect, h: 2, seed: (Math.random() * 2 ** 31) | 0, max: t.max }; this.piles.set(t.id, p); }
      const r = p.rect;
      if (Math.abs(r.x - t.rect.x) > 1 || Math.abs(r.y - t.rect.y) > 1 || Math.abs(r.width - t.rect.width) > 1) {
        if (p.h > 3) bursts.push({ rect: r, h: p.h });
        p.h = 0; p.rect = t.rect;
      } else {
        p.h = Math.min(p.max, p.h + rate * dt);
      }
      const top = t.rect.y;
      const inset = 9;
      let segs = [[t.rect.x + inset, t.rect.x + t.rect.width - inset]];
      for (let j = 0; j < i && segs.length; j++) {
        const o = targets[j];
        if (!o.occluder) continue;
        const or = o.rect;
        if (or.y < top + 2 && or.y + or.height > top - p.h - 1) segs = subtract(segs, or.x, or.x + or.width);
      }
      if (!segs.length) return;
      for (const [id, { display }] of this.overlays) {
        const b = display.bounds;
        if (top < b.y || top > b.y + b.height) continue;
        const h = Math.floor(Math.min(p.h, top - display.workArea.y) * 2) / 2;
        if (h <= 0.8) continue;
        for (const [a, c] of segs) {
          const x0 = Math.max(a, b.x), x1 = Math.min(c, b.x + b.width);
          if (x1 - x0 > 6) caps.get(id).push({ x0: x0 - b.x, x1: x1 - b.x, y: top - b.y, h, seed: p.seed,
                                                originX: t.rect.x - b.x, maxH: p.max });
        }
      }
    });
    for (const k of [...this.piles.keys()]) if (!seen.has(k)) this.piles.delete(k);
    for (const [id, { win }] of this.overlays) {
      if (!win.isDestroyed()) win.webContents.send('winter:caps', { caps: caps.get(id), icicles: this.cfg.icicles });
    }
    this.emitBursts(bursts);
  }

  emitBursts(bursts) {
    for (const { rect, h } of bursts) {
      for (const { win, display } of this.overlays.values()) {
        const b = display.bounds;
        if (rect.y < b.y || rect.y > b.y + b.height || win.isDestroyed()) continue;
        const x0 = Math.max(rect.x + 8, b.x), x1 = Math.min(rect.x + rect.width - 8, b.x + b.width);
        if (x1 > x0) win.webContents.send('winter:burst', { x0: x0 - b.x, x1: x1 - b.x, y: rect.y - b.y, h });
      }
    }
  }
}

function subtract(segs, a, b) {
  const out = [];
  for (const [s, e] of segs) {
    if (b <= s || a >= e) { out.push([s, e]); continue; }
    if (a > s) out.push([s, a]);
    if (b < e) out.push([b, e]);
  }
  return out;
}

module.exports = { Winter };
