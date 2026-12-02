'use strict';
/**
 * Platform helpers:
 *  - keep "desktop level" widgets below other windows,
 *  - enumerate other apps' windows (front-to-back) for snow drifts,
 *  - check the mouse button during drags.
 * Everything is best-effort: on failure we just return empty results.
 */
const { screen } = require('electron');
const { execFile } = require('child_process');

const isWin = process.platform === 'win32';
const isLinux = process.platform === 'linux';
const isWayland = isLinux && (process.env.XDG_SESSION_TYPE === 'wayland' && !process.env.DISPLAY);

function handleOf(win) {
  try {
    const buf = win.getNativeWindowHandle();
    return buf.length >= 8 ? buf.readBigUInt64LE(0) : BigInt(buf.readUInt32LE(0));
  } catch { return 0n; }
}

// ---------------------------------------------------------------- Windows
let W = null;
function win32() {
  if (W !== null) return W;
  W = false;
  try {
    const koffi = require('koffi');
    const user32 = koffi.load('user32.dll');
    const dwmapi = koffi.load('dwmapi.dll');
    const EnumProc = koffi.proto('bool __stdcall DeskEnumProc(intptr_t hwnd, intptr_t lParam)');
    W = {
      koffi,
      EnumWindows: user32.func('bool __stdcall EnumWindows(DeskEnumProc *cb, intptr_t lParam)'),
      IsWindowVisible: user32.func('bool __stdcall IsWindowVisible(intptr_t hwnd)'),
      IsIconic: user32.func('bool __stdcall IsIconic(intptr_t hwnd)'),
      GetWindowTextW: user32.func('int __stdcall GetWindowTextW(intptr_t hwnd, void *buf, int max)'),
      GetWindowLongPtrW: user32.func('intptr_t __stdcall GetWindowLongPtrW(intptr_t hwnd, int idx)'),
      SetWindowPos: user32.func('bool __stdcall SetWindowPos(intptr_t hwnd, intptr_t after, int x, int y, int cx, int cy, uint32 flags)'),
      GetAsyncKeyState: user32.func('int16 __stdcall GetAsyncKeyState(int vk)'),
      DwmGetWindowAttribute: dwmapi.func('long __stdcall DwmGetWindowAttribute(intptr_t hwnd, uint32 attr, void *pv, uint32 cb)'),
    };
  } catch (e) {
    console.warn('koffi unavailable:', e.message);
  }
  return W;
}

function sendToBottom(win) {
  if (isWin) {
    const w = win32();
    if (!w) return;
    const HWND_BOTTOM = 1, SWP_NOSIZE = 0x1, SWP_NOMOVE = 0x2, SWP_NOACTIVATE = 0x10;
    try { w.SetWindowPos(handleOf(win), HWND_BOTTOM, 0, 0, 0, 0, SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE); } catch { /* ignore */ }
  } else if (isLinux && !isWayland) {
    const id = '0x' + handleOf(win).toString(16);
    execFile('wmctrl', ['-i', '-r', id, '-b', 'add,below,sticky'], () => {});
    execFile('wmctrl', ['-i', '-r', id, '-b', 'add,skip_taskbar,skip_pager'], () => {});
  }
}

function undoBottom(win) {
  if (isLinux && !isWayland) {
    execFile('wmctrl', ['-i', '-r', '0x' + handleOf(win).toString(16), '-b', 'remove,below'], () => {});
  }
}

function isMouseDown() {
  if (!isWin) return null; // unknown
  const w = win32();
  if (!w) return null;
  try { return (w.GetAsyncKeyState(0x01) & 0x8000) !== 0; } catch { return null; }
}

function enumWin32(exclude) {
  const w = win32();
  if (!w) return [];
  const out = [];
  const rect = Buffer.alloc(16);
  const cloak = Buffer.alloc(4);
  const title = Buffer.alloc(512);
  const GWL_EXSTYLE = -20, WS_EX_TOOLWINDOW = 0x80, DWMWA_EXTENDED_FRAME_BOUNDS = 9, DWMWA_CLOAKED = 14;
  w.EnumWindows((hwnd) => {
    try {
      const h = BigInt(hwnd);
      if (exclude.has(h)) return true;
      if (!w.IsWindowVisible(hwnd) || w.IsIconic(hwnd)) return true;
      if (Number(w.GetWindowLongPtrW(hwnd, GWL_EXSTYLE)) & WS_EX_TOOLWINDOW) return true;
      cloak.writeInt32LE(0, 0);
      w.DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, cloak, 4);
      if (cloak.readInt32LE(0) !== 0) return true;
      const len = w.GetWindowTextW(hwnd, title, 255);
      if (len <= 0) return true;
      const name = title.toString('utf16le', 0, len * 2);
      if (name === 'Program Manager') return true;
      if (w.DwmGetWindowAttribute(hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, rect, 16) !== 0) return true;
      const r = { x: rect.readInt32LE(0), y: rect.readInt32LE(4) };
      r.width = rect.readInt32LE(8) - r.x;
      r.height = rect.readInt32LE(12) - r.y;
      if (r.width < 80 || r.height < 60) return true;
      out.push({ id: h.toString(), rect: screen.screenToDipRect(null, r) });
    } catch { /* ignore one window */ }
    return true;
  }, 0);
  return out;
}

// ---------------------------------------------------------------- Linux (X11)
let linuxBusy = false;
let linuxCache = [];
let haveTools = null;

function enumLinux(exclude) {
  if (isWayland) return [];
  if (haveTools === false) return [];
  if (!linuxBusy) {
    linuxBusy = true;
    // One shell call: stacking order + geometry + hidden state of every client window.
    const script = `
      cur=$(wmctrl -d 2>/dev/null | awk '$2=="*"{print $1}')
      echo "CUR $cur"
      xprop -root _NET_CLIENT_LIST_STACKING | sed 's/.*# //' | tr ',' '\\n' | tr -d ' '
      echo "GEOM"
      wmctrl -lG
      echo "HIDDEN"
      for w in $(xprop -root _NET_CLIENT_LIST_STACKING | sed 's/.*# //' | tr ',' ' '); do
        xprop -id $w _NET_WM_STATE 2>/dev/null | grep -q HIDDEN && echo $w
      done`;
    execFile('sh', ['-c', script], { timeout: 2000 }, (err, stdout) => {
      linuxBusy = false;
      if (err && !stdout) { haveTools = false; return; }
      haveTools = true;
      const lines = stdout.split('\n');
      const cur = (lines.shift() || '').replace('CUR', '').trim();
      const stacking = [];
      let i = 0;
      for (; i < lines.length && lines[i] !== 'GEOM'; i++) if (lines[i]) stacking.push(BigInt(lines[i]));
      const geom = new Map();
      for (i++; i < lines.length && lines[i] !== 'HIDDEN'; i++) {
        const p = lines[i].trim().split(/\s+/);
        if (p.length < 6) continue;
        if (cur !== '' && p[1] !== '-1' && p[1] !== cur) continue;
        geom.set(BigInt(p[0]), { x: +p[2], y: +p[3], width: +p[4], height: +p[5] });
      }
      const hidden = new Set();
      for (i++; i < lines.length; i++) if (lines[i]) hidden.add(BigInt(lines[i]));
      const scale = screen.getPrimaryDisplay().scaleFactor || 1;
      const out = [];
      for (const id of stacking.reverse()) { // front-to-back
        const g = geom.get(id);
        if (!g || hidden.has(id) || exclude.has(id) || g.width < 80 || g.height < 60) continue;
        out.push({ id: id.toString(), rect: { x: g.x / scale, y: g.y / scale, width: g.width / scale, height: g.height / scale } });
      }
      linuxCache = out;
    });
  }
  return linuxCache;
}

/** Other applications' windows, front-to-back, in DIP screen coordinates. */
function listWindows(exclude) {
  try {
    if (isWin) return enumWin32(exclude);
    if (isLinux) return enumLinux(exclude);
  } catch (e) { /* ignore */ }
  return [];
}

module.exports = { handleOf, sendToBottom, undoBottom, isMouseDown, listWindows, isWin, isLinux, isWayland };
