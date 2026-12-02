'use strict';
const { contextBridge, ipcRenderer, webUtils } = require('electron');

const invoke = (ch) => (...args) => ipcRenderer.invoke(ch, ...args);
contextBridge.exposeInMainWorld('api', {
  state: invoke('app:state'),
  onState: (cb) => ipcRenderer.on('app:state', (_e, s) => cb(s)),
  onNavigate: (cb) => ipcRenderer.on('app:navigate', (_e, n) => cb(n)),
  onToast: (cb) => ipcRenderer.on('app:toast', (_e, t) => cb(t)),
  add: invoke('inst:add'),
  update: invoke('inst:update'),
  remove: invoke('inst:remove'),
  removeAll: invoke('inst:removeAll'),
  reload: invoke('inst:reload'),
  reveal: invoke('inst:reveal'),
  setSetting: invoke('app:setting'),
  setWinter: invoke('winter:set'),
  shake: invoke('winter:shake'),
  saveCustom: invoke('custom:save'),
  deleteCustom: invoke('custom:delete'),
  importWidget: invoke('custom:import'),
  showInFolder: invoke('custom:show'),
  openFolder: invoke('app:openFolder'),
  autostart: invoke('app:autostart'),
  preview: {
    system: invoke('desk:system'),
    get: invoke('desk:storage:get'),
    set: invoke('desk:storage:set'),
    open: invoke('desk:open'),
  },
  pathForFile: (f) => webUtils.getPathForFile(f),
});
