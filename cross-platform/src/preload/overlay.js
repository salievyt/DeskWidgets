'use strict';
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('overlay', {
  on(channel, cb) {
    if (!['winter:config', 'winter:caps', 'winter:burst', 'guides'].includes(channel)) return;
    ipcRenderer.on(channel, (_e, data) => cb(data));
  },
});
