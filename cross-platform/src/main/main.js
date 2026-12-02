'use strict';
const { app, BrowserWindow, ipcMain, Tray, Menu, nativeImage, dialog, shell, screen, nativeTheme } = require('electron');
const path = require('path');
const fs = require('fs');
const os = require('os');
const { Store } = require('./store');
const { WidgetManager, safeOpen } = require('./widgets');
const { Winter } = require('./winter');
const system = require('./system');

if (process.env.DESK_USERDATA) app.setPath('userData', process.env.DESK_USERDATA);
if (!app.requestSingleInstanceLock()) { app.quit(); process.exit(0); }
if (process.platform === 'linux') app.commandLine.appendSwitch('enable-transparent-visuals');

const ICON = path.join(__dirname, '..', 'assets', 'icon.png');
let store, widgets, winter, mainWindow, tray;
let quitting = false;

function publicState() {
  const defOut = (d) => ({ id: d.id, manifest: d.manifest, html: d.html, isBuiltIn: d.isBuiltIn,
                           folderURL: require('url').pathToFileURL(d.folder + path.sep).href });
  return {
    builtIns: store.builtIns.map(defOut),
    custom: store.custom.map(defOut),
    instances: store.instances,
    settings: store.settings,
    platform: process.platform,
    widgetsDir: store.widgetsDir,
    baseCSSURL: require('url').pathToFileURL(path.join(__dirname, '..', 'widgets', 'base.css')).href,
  };
}

function changed(toast) {
  if (mainWindow && !mainWindow.isDestroyed()) {
    mainWindow.webContents.send('app:state', publicState());
    if (toast) mainWindow.webContents.send('app:toast', toast);
  }
  updateTray();
}

function navigate(payload) {
  showMain();
  const send = () => mainWindow.webContents.send('app:navigate', payload);
  if (mainWindow.webContents.isLoading()) mainWindow.webContents.once('did-finish-load', send); else send();
}

function createMain() {
  const isWin = process.platform === 'win32';
  mainWindow = new BrowserWindow({
    width: 1200, height: 800, minWidth: 980, minHeight: 640, show: false,
    title: 'DeskWidgets', icon: ICON,
    backgroundColor: nativeTheme.shouldUseDarkColors ? '#1c1c22' : '#f4f4f7',
    ...(isWin ? { titleBarStyle: 'hidden', titleBarOverlay: { color: '#00000000', symbolColor: nativeTheme.shouldUseDarkColors ? '#ffffff' : '#222222', height: 40 } } : {}),
    webPreferences: { preload: path.join(__dirname, '..', 'preload', 'app.js'), contextIsolation: true, sandbox: true },
  });
  mainWindow.setMenuBarVisibility(false);
  mainWindow.loadFile(path.join(__dirname, '..', 'renderer', 'app', 'index.html'));
  mainWindow.once('ready-to-show', () => { if (!process.argv.includes('--hidden')) mainWindow.show(); });
  mainWindow.on('close', (e) => { if (!quitting) { e.preventDefault(); mainWindow.hide(); } });
  mainWindow.webContents.setWindowOpenHandler(({ url }) => { safeOpen(url); return { action: 'deny' }; });
}

function showMain() {
  if (!mainWindow || mainWindow.isDestroyed()) createMain();
  if (mainWindow.isMinimized()) mainWindow.restore();
  mainWindow.show();
  mainWindow.focus();
}

function updateTray() {
  if (!tray) return;
  const s = store.settings;
  const addItems = (list) => list.map((d) => ({ label: `${d.manifest.icon}  ${d.manifest.name}`, click: () => widgets.add(d.id) }));
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: 'Открыть DeskWidgets', click: showMain },
    { type: 'separator' },
    { label: 'Режим перемещения', type: 'checkbox', checked: s.layoutMode, click: (i) => widgets.setLayoutMode(i.checked) },
    { label: 'Привязка к другим виджетам', type: 'checkbox', checked: s.snapping, click: (i) => { s.snapping = i.checked; store.saveSettings(); changed(); } },
    { label: 'Скрыть виджеты', type: 'checkbox', checked: s.hidden, click: (i) => widgets.setHidden(i.checked) },
    { type: 'separator' },
    { label: '❄  Зимний режим', type: 'checkbox', checked: s.winter.enabled, click: (i) => { winter.set({ enabled: i.checked }); changed(); } },
    ...(s.winter.enabled ? [{ label: 'Стряхнуть снег', click: () => winter.shake() }] : []),
    { type: 'separator' },
    { label: 'Добавить виджет', submenu: [...addItems(store.builtIns), ...(store.custom.length ? [{ type: 'separator' }, ...addItems(store.custom)] : [])] },
    { label: 'Новый виджет…', click: () => navigate({ route: 'editor', newWidget: true }) },
    { type: 'separator' },
    { label: 'Выйти', click: () => { quitting = true; app.quit(); } },
  ]));
}

function autostartFile() { return path.join(os.homedir(), '.config', 'autostart', 'deskwidgets.desktop'); }
function getAutostart() {
  if (process.platform === 'linux') return fs.existsSync(autostartFile());
  return app.getLoginItemSettings().openAtLogin;
}
function setAutostart(on) {
  if (process.platform === 'linux') {
    const f = autostartFile();
    if (on) {
      const exec = process.env.APPIMAGE || process.execPath;
      fs.mkdirSync(path.dirname(f), { recursive: true });
      fs.writeFileSync(f, `[Desktop Entry]\nType=Application\nName=DeskWidgets\nExec="${exec}" --hidden\nX-GNOME-Autostart-enabled=true\n`);
    } else fs.rmSync(f, { force: true });
  } else {
    app.setLoginItemSettings({ openAtLogin: on, args: ['--hidden'] });
  }
  return getAutostart();
}

function registerIPC() {
  ipcMain.on('widget:init', (e) => { e.returnValue = widgets.initFor(e.sender); });
  const winOf = (e) => BrowserWindow.fromWebContents(e.sender);
  ipcMain.on('widget:drag-start', (e) => { const w = winOf(e); if (w) widgets.startDrag(w); });
  ipcMain.on('widget:drag-end', () => widgets.endDrag());
  ipcMain.on('widget:drag-alt', (e, alt) => { const w = winOf(e); if (w) widgets.setDragAlt(w, !!alt); });
  ipcMain.on('widget:menu', (e) => { const w = winOf(e); if (w) widgets.menu(w); });

  ipcMain.handle('desk:system', () => system.snapshot());
  ipcMain.handle('desk:storage:get', (_e, scope, key) => store.storageGet(String(scope), String(key)));
  ipcMain.handle('desk:storage:set', (_e, scope, key, value) => { store.storageSet(String(scope), String(key), value); return true; });
  ipcMain.handle('desk:open', (_e, url) => { safeOpen(String(url)); return true; });

  ipcMain.handle('app:state', () => publicState());
  ipcMain.handle('inst:add', (_e, id) => widgets.add(id));
  ipcMain.handle('inst:update', (_e, patch) => widgets.update(patch));
  ipcMain.handle('inst:remove', (_e, id) => widgets.remove(id));
  ipcMain.handle('inst:removeAll', () => widgets.removeAll());
  ipcMain.handle('inst:reload', (_e, id) => widgets.reload(id));
  ipcMain.handle('inst:reveal', (_e, id) => widgets.reveal(id));
  ipcMain.handle('app:setting', (_e, key, value) => {
    if (key === 'layoutMode') widgets.setLayoutMode(!!value);
    else if (key === 'hidden') widgets.setHidden(!!value);
    else if (key === 'snapping') { store.settings.snapping = !!value; store.saveSettings(); changed(); }
  });
  ipcMain.handle('winter:set', (_e, patch) => { winter.set(patch); changed(); });
  ipcMain.handle('winter:shake', () => winter.shake());
  ipcMain.handle('custom:save', (_e, { id, manifest, html, addToDesktop }) => {
    const def = store.saveCustom({ id, manifest, html });
    if (!def) return null;
    widgets.refreshDefinition(def.id);
    if (addToDesktop) widgets.add(def.id); else changed('Сохранено');
    return def.id;
  });
  ipcMain.handle('custom:delete', (_e, id) => { widgets.removeDefinition(id); store.deleteCustom(id); changed('Виджет удалён'); });
  ipcMain.handle('custom:import', async () => {
    const r = await dialog.showOpenDialog(mainWindow, {
      title: 'Импорт виджета', properties: ['openFile', 'openDirectory'],
      filters: [{ name: 'HTML', extensions: ['html', 'htm'] }],
    });
    if (r.canceled || !r.filePaths[0]) return false;
    try { store.importPath(r.filePaths[0]); changed('Виджет импортирован'); return true; }
    catch (err) { changed('Ошибка импорта: ' + err.message); return false; }
  });
  ipcMain.handle('custom:show', (_e, id) => { const d = store.definition(id); if (d) shell.showItemInFolder(path.join(d.folder, 'index.html')); });
  ipcMain.handle('app:openFolder', () => shell.openPath(store.widgetsDir));
  ipcMain.handle('app:autostart', (_e, value) => (value === undefined ? getAutostart() : setAutostart(!!value)));
}

app.on('second-instance', showMain);
app.on('before-quit', () => { quitting = true; store?.flush(); });
app.on('window-all-closed', () => { /* keep running in the tray */ });

app.whenReady().then(async () => {
  // Linux compositors need a moment before transparent windows work reliably.
  if (process.platform === 'linux') await new Promise((r) => setTimeout(r, 400));
  store = new Store();
  widgets = new WidgetManager(store, {
    changed,
    edit: (def, asCopy) => navigate({ route: 'editor', editId: def.id, asCopy }),
    configure: (instanceId) => navigate({ route: 'desktop', configure: instanceId }),
  });
  winter = new Winter(store, widgets);
  registerIPC();
  createMain();
  widgets.boot();
  winter.refresh();

  try {
    const img = nativeImage.createFromPath(ICON).resize({ width: process.platform === 'win32' ? 16 : 22 });
    tray = new Tray(img);
    tray.setToolTip('DeskWidgets');
    tray.on('click', showMain);
    updateTray();
  } catch (e) { console.warn('Tray unavailable:', e.message); }

  // Debug helper: DESK_SNAPSHOT=<dir> saves screenshots of every page, then quits.
  if (process.env.DESK_SNAPSHOT) require('./snapshot').run(mainWindow, widgets, process.env.DESK_SNAPSHOT, () => { quitting = true; app.quit(); });
});
