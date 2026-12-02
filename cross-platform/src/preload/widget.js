'use strict';
// Runs in every desktop widget. Exposes the `desk` API and handles drag / layout mode / context menu.
const { contextBridge, ipcRenderer, webFrame } = require('electron');

const init = ipcRenderer.sendSync('widget:init');
const settingsListeners = new Set();
let settings = init.settings || {};

webFrame.insertCSS(`
  :where(html){background:transparent} :where(body){margin:0}
  html{height:100%;overflow:hidden;clip-path:inset(0 round ${init.radius}px)}
  ${init.glass ? `html{background:rgba(28,28,38,.58)!important;box-shadow:inset 0 0 0 1px rgba(255,255,255,.16);
    border-radius:${init.radius}px}` : ''}
`);

async function battery() {
  try {
    const b = await navigator.getBattery();
    // Desktops report a permanently full, charging "battery".
    if (b.level === 1 && b.charging && b.chargingTime === 0 && b.dischargingTime === Infinity) return null;
    return { percent: b.level * 100, charging: b.charging, pluggedIn: b.charging || b.level === 1 };
  } catch { return null; }
}

contextBridge.exposeInMainWorld('desk', {
  instanceId: init.scope,
  get settings() { return settings; },
  onSettings(cb) { if (typeof cb === 'function') settingsListeners.add(cb); },
  async system() {
    const s = await ipcRenderer.invoke('desk:system');
    s.battery = await battery();
    return s;
  },
  storage: {
    async get(key, fallback = null) {
      const v = await ipcRenderer.invoke('desk:storage:get', init.scope, String(key));
      return v === null || v === undefined ? fallback : v;
    },
    set: (key, value) => ipcRenderer.invoke('desk:storage:set', init.scope, String(key), JSON.parse(JSON.stringify(value ?? null))),
    remove: (key) => ipcRenderer.invoke('desk:storage:set', init.scope, String(key), null),
  },
  open: (url) => ipcRenderer.invoke('desk:open', String(url)),
});

ipcRenderer.on('widget:settings', (_e, v) => {
  settings = v || {};
  settingsListeners.forEach((cb) => { try { cb(settings); } catch (e) { console.error(e); } });
});

// ---------------------------------------------------------------- drag & layout mode
let state = { layoutMode: false, locked: false, name: '', radius: 22 };
let overlay = null;

function renderOverlay() {
  if (!document.body) return;
  if (!overlay) {
    overlay = document.createElement('div');
    overlay.setAttribute('style', `position:fixed;inset:0;z-index:2147483647;display:none;align-items:center;justify-content:center;
      cursor:grab;background:rgba(10,132,255,.16);border:2px dashed #0a84ff;box-sizing:border-box;font:600 12px system-ui,sans-serif`);
    overlay.innerHTML = '<span style="background:#0a84ff;color:#fff;padding:5px 12px;border-radius:99px"></span>';
    document.body.appendChild(overlay);
  }
  overlay.style.borderRadius = state.radius + 'px';
  overlay.firstChild.textContent = '✥  ' + state.name;
  overlay.style.display = state.layoutMode && !state.locked ? 'flex' : 'none';
}

ipcRenderer.on('widget:state', (_e, s) => { state = s; renderOverlay(); });
ipcRenderer.on('widget:blink', () => {
  document.documentElement.animate([{ opacity: 0.2 }, { opacity: 1 }], { duration: 250, iterations: 3 });
});
window.addEventListener('DOMContentLoaded', renderOverlay);

let dragging = false;
window.addEventListener('mousedown', (e) => {
  if (e.button !== 0 || state.locked) return;
  if (state.layoutMode || e.ctrlKey || e.metaKey) {
    e.preventDefault();
    e.stopImmediatePropagation();
    dragging = true;
    ipcRenderer.send('widget:drag-start');
  }
}, true);
window.addEventListener('mouseup', () => { if (dragging) { dragging = false; ipcRenderer.send('widget:drag-end'); } }, true);
for (const type of ['keydown', 'keyup']) {
  window.addEventListener(type, (e) => { if (dragging) ipcRenderer.send('widget:drag-alt', e.altKey); }, true);
}
window.addEventListener('mousemove', (e) => {
  if (dragging) {
    if (e.buttons === 0) { dragging = false; ipcRenderer.send('widget:drag-end'); return; }
    ipcRenderer.send('widget:drag-alt', e.altKey);
  }
}, true);
window.addEventListener('contextmenu', (e) => { e.preventDefault(); ipcRenderer.send('widget:menu'); }, true);
