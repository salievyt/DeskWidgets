import Foundation

enum Templates {
    struct Template: Identifiable {
        let id: String
        let name: String
        let icon: String
        let width: Double
        let height: Double
        let html: String
    }

    static let starter = Template(id: "starter", name: "Мой виджет", icon: "sparkles", width: 280, height: 180, html: #"""
<!--
  Мой первый виджет ✨
  Это обычная HTML-страница: пишите HTML, CSS и JavaScript.
  Доступно API:
    await desk.system()            — CPU, память, диск, батарея
    await desk.storage.get(k, def) — прочитать сохранённое значение
    await desk.storage.set(k, v)   — сохранить значение
    desk.open(url)                 — открыть ссылку в браузере
-->
<style>
  body {
    font-family: -apple-system, sans-serif;
    color: white;
    height: 100vh;
    display: grid;
    place-items: center;
    text-align: center;
  }
  .value { font-size: 54px; font-weight: 700; letter-spacing: -1px;
           background: linear-gradient(90deg, #64d2ff, #bf5af2);
           -webkit-background-clip: text; color: transparent; }
  .label { opacity: .6; font-size: 13px; }
</style>

<div>
  <div class="value" id="cpu">—</div>
  <div class="label">загрузка процессора</div>
</div>

<script>
  async function update() {
    const s = await desk.system();
    cpu.textContent = Math.round(s.cpu) + '%';
  }
  update();
  setInterval(update, 2000);
</script>
"""#)

    static let blank = Template(id: "blank", name: "Пустой", icon: "square.dashed", width: 240, height: 160, html: #"""
<style>
  body { font-family: -apple-system, sans-serif; color: white; padding: 18px; }
</style>

<h3>Привет!</h3>

<script>
</script>
"""#)

    static let clock = Template(id: "clock", name: "Часы", icon: "clock.fill", width: 260, height: 120, html: #"""
<style>
  body { font-family: -apple-system, sans-serif; color: white; height: 100vh;
         display: flex; align-items: center; justify-content: center; }
  #t { font-size: 56px; font-weight: 200; font-variant-numeric: tabular-nums; }
</style>
<div id="t"></div>
<script>
  const tick = () => t.textContent = new Date().toLocaleTimeString('ru-RU');
  tick(); setInterval(tick, 1000);
</script>
"""#)

    static let counter = Template(id: "counter", name: "Счётчик", icon: "plusminus", width: 220, height: 180, html: #"""
<!-- Пример сохранения данных: значение переживёт перезапуск -->
<style>
  body { font-family: -apple-system, sans-serif; color: white; height: 100vh;
         display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px; }
  #n { font-size: 60px; font-weight: 700; }
  button { font: inherit; font-size: 20px; width: 44px; height: 44px; border-radius: 50%;
           border: 0; color: white; background: rgba(255,255,255,.15); cursor: pointer; }
  button:hover { background: rgba(255,255,255,.28); }
</style>
<div id="n">0</div>
<div><button id="minus">−</button> <button id="plus">+</button></div>
<script>
  let value = 0;
  const render = () => n.textContent = value;
  const change = d => { value += d; render(); desk.storage.set('value', value); };
  plus.onclick = () => change(1);
  minus.onclick = () => change(-1);
  desk.storage.get('value', 0).then(v => { value = v; render(); });
</script>
"""#)

    static let api = Template(id: "api", name: "Данные из интернета", icon: "network", width: 300, height: 170, html: #"""
<!-- Пример запроса к открытому API (курс биткоина, CoinGecko) -->
<style>
  body { font-family: -apple-system, sans-serif; color: white; padding: 18px 20px; }
  .label { font-size: 12px; opacity: .6; text-transform: uppercase; letter-spacing: 1px; }
  #price { font-size: 44px; font-weight: 600; margin: 6px 0; }
  #ch { font-size: 14px; }
</style>
<div class="label">Bitcoin · USD</div>
<div id="price">…</div>
<div id="ch"></div>
<script>
  async function load() {
    try {
      const r = await fetch('https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd&include_24hr_change=true');
      const d = (await r.json()).bitcoin;
      price.textContent = '$' + Math.round(d.usd).toLocaleString('ru-RU');
      const c = d.usd_24h_change;
      ch.textContent = (c >= 0 ? '▲ ' : '▼ ') + Math.abs(c).toFixed(2) + '% за 24 ч';
      ch.style.color = c >= 0 ? '#30d158' : '#ff453a';
    } catch (e) { price.textContent = 'Нет сети'; }
  }
  load(); setInterval(load, 60000);
</script>
"""#)

    static let all: [Template] = [starter, blank, clock, counter, api]
}
