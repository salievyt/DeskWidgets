'use strict';
// Debug helper: DESK_SNAPSHOT=<dir> electron .  -> screenshots of every page and of desktop widgets.
const fs = require('fs');
const path = require('path');
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function run(main, widgets, dir, done) {
  fs.mkdirSync(dir, { recursive: true });
  try {
    await new Promise((r) => (main.webContents.isLoading() ? main.webContents.once('did-finish-load', r) : r()));
    main.setSize(1280, 820);
    main.show();
    await wait(1500);
    const shot = async (win, name) => fs.writeFileSync(path.join(dir, name + '.png'), (await win.webContents.capturePage()).toPNG());
    if (process.env.DESK_SNAPSHOT_ADD) {
      for (const id of process.env.DESK_SNAPSHOT_ADD.split(',')) widgets.add(id);
      await wait(1500);
    }
    for (const r of ['gallery', 'desktop', 'mine', 'editor', 'winter', 'docs']) {
      await main.webContents.executeJavaScript(`go(${JSON.stringify(r)})`);
      await wait(r === 'gallery' ? 4000 : 2500);
      await shot(main, 'page-' + r);
    }
    await main.webContents.executeJavaScript(`openSettings.add(S.instances[0]?.id); go('desktop')`);
    await wait(2500);
    await shot(main, 'page-desktop-settings');
    let i = 0;
    for (const w of widgets.windows.values()) await shot(w, 'widget-' + i++);
  } catch (e) {
    fs.writeFileSync(path.join(dir, 'error.txt'), String(e.stack || e));
  }
  done();
}
module.exports = { run };
