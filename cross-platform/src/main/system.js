'use strict';
const os = require('os');
const fs = require('fs');

let prev = null;
let lastCpu = 0;
let lastAt = 0;

function cpuUsage() {
  const now = Date.now();
  if (now - lastAt < 900) return lastCpu;
  const t = os.cpus().reduce((acc, c) => {
    acc.idle += c.times.idle;
    acc.total += c.times.user + c.times.nice + c.times.sys + c.times.idle + c.times.irq;
    return acc;
  }, { idle: 0, total: 0 });
  if (prev) {
    const dt = t.total - prev.total;
    if (dt > 0) lastCpu = (1 - (t.idle - prev.idle) / dt) * 100;
  } else if (t.total > 0) {
    lastCpu = (1 - t.idle / t.total) * 100;
  }
  prev = t;
  lastAt = now;
  return lastCpu;
}

function memory() {
  const total = os.totalmem();
  let free = os.freemem();
  if (process.platform === 'linux') {
    // freemem() on Linux excludes reclaimable cache; MemAvailable is what users expect.
    try {
      const m = /MemAvailable:\s+(\d+)/.exec(fs.readFileSync('/proc/meminfo', 'utf8'));
      if (m) free = Number(m[1]) * 1024;
    } catch { /* ignore */ }
  }
  const used = total - free;
  return { used, total, percent: total ? (used / total) * 100 : 0 };
}

function disk() {
  const root = process.platform === 'win32' ? (process.env.SystemDrive || 'C:') + '\\' : '/';
  try {
    const s = fs.statfsSync(root);
    const total = s.blocks * s.bsize;
    const free = s.bavail * s.bsize;
    const used = total - free;
    return { used, total, free, percent: total ? (used / total) * 100 : 0 };
  } catch {
    return { used: 0, total: 0, free: 0, percent: 0 };
  }
}

function snapshot() {
  return {
    cpu: cpuUsage(),
    memory: memory(),
    disk: disk(),
    uptime: os.uptime(),
    host: os.hostname(),
    os: `${os.type()} ${os.release()}`,
    cores: os.cpus().length,
    battery: null, // filled in by the widget preload via navigator.getBattery()
  };
}

module.exports = { snapshot };
