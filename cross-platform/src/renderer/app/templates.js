window.TEMPLATES = [
 {
  "id": "starter",
  "name": "Мой виджет",
  "icon": "✨",
  "width": 280,
  "height": 180,
  "html": "<!--\n  Мой первый виджет ✨\n  Это обычная HTML-страница: пишите HTML, CSS и JavaScript.\n  Доступно API:\n    await desk.system()            — CPU, память, диск, батарея\n    await desk.storage.get(k, def) — прочитать сохранённое значение\n    await desk.storage.set(k, v)   — сохранить значение\n    desk.open(url)                 — открыть ссылку в браузере\n-->\n<style>\n  body {\n    font-family: -apple-system, sans-serif;\n    color: white;\n    height: 100vh;\n    display: grid;\n    place-items: center;\n    text-align: center;\n  }\n  .value { font-size: 54px; font-weight: 700; letter-spacing: -1px;\n           background: linear-gradient(90deg, #64d2ff, #bf5af2);\n           -webkit-background-clip: text; color: transparent; }\n  .label { opacity: .6; font-size: 13px; }\n</style>\n\n<div>\n  <div class=\"value\" id=\"cpu\">—</div>\n  <div class=\"label\">загрузка процессора</div>\n</div>\n\n<script>\n  async function update() {\n    const s = await desk.system();\n    cpu.textContent = Math.round(s.cpu) + '%';\n  }\n  update();\n  setInterval(update, 2000);\n</script>"
 },
 {
  "id": "blank",
  "name": "Пустой",
  "icon": "⬜",
  "width": 240,
  "height": 160,
  "html": "<style>\n  body { font-family: -apple-system, sans-serif; color: white; padding: 18px; }\n</style>\n\n<h3>Привет!</h3>\n\n<script>\n</script>"
 },
 {
  "id": "clock",
  "name": "Часы",
  "icon": "🕐",
  "width": 260,
  "height": 120,
  "html": "<style>\n  body { font-family: -apple-system, sans-serif; color: white; height: 100vh;\n         display: flex; align-items: center; justify-content: center; }\n  #t { font-size: 56px; font-weight: 200; font-variant-numeric: tabular-nums; }\n</style>\n<div id=\"t\"></div>\n<script>\n  const tick = () => t.textContent = new Date().toLocaleTimeString('ru-RU');\n  tick(); setInterval(tick, 1000);\n</script>"
 },
 {
  "id": "counter",
  "name": "Счётчик",
  "icon": "➕",
  "width": 220,
  "height": 180,
  "html": "<!-- Пример сохранения данных: значение переживёт перезапуск -->\n<style>\n  body { font-family: -apple-system, sans-serif; color: white; height: 100vh;\n         display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px; }\n  #n { font-size: 60px; font-weight: 700; }\n  button { font: inherit; font-size: 20px; width: 44px; height: 44px; border-radius: 50%;\n           border: 0; color: white; background: rgba(255,255,255,.15); cursor: pointer; }\n  button:hover { background: rgba(255,255,255,.28); }\n</style>\n<div id=\"n\">0</div>\n<div><button id=\"minus\">−</button> <button id=\"plus\">+</button></div>\n<script>\n  let value = 0;\n  const render = () => n.textContent = value;\n  const change = d => { value += d; render(); desk.storage.set('value', value); };\n  plus.onclick = () => change(1);\n  minus.onclick = () => change(-1);\n  desk.storage.get('value', 0).then(v => { value = v; render(); });\n</script>"
 },
 {
  "id": "api",
  "name": "Данные из интернета",
  "icon": "🌐",
  "width": 300,
  "height": 170,
  "html": "<!-- Пример запроса к открытому API (курс биткоина, CoinGecko) -->\n<style>\n  body { font-family: -apple-system, sans-serif; color: white; padding: 18px 20px; }\n  .label { font-size: 12px; opacity: .6; text-transform: uppercase; letter-spacing: 1px; }\n  #price { font-size: 44px; font-weight: 600; margin: 6px 0; }\n  #ch { font-size: 14px; }\n</style>\n<div class=\"label\">Bitcoin · USD</div>\n<div id=\"price\">…</div>\n<div id=\"ch\"></div>\n<script>\n  async function load() {\n    try {\n      const r = await fetch('https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd&include_24hr_change=true');\n      const d = (await r.json()).bitcoin;\n      price.textContent = '$' + Math.round(d.usd).toLocaleString('ru-RU');\n      const c = d.usd_24h_change;\n      ch.textContent = (c >= 0 ? '▲ ' : '▼ ') + Math.abs(c).toFixed(2) + '% за 24 ч';\n      ch.style.color = c >= 0 ? '#30d158' : '#ff453a';\n    } catch (e) { price.textContent = 'Нет сети'; }\n  }\n  load(); setInterval(load, 60000);\n</script>"
 },
 {
  "id": "settings",
  "name": "С настройками",
  "icon": "🎛️",
  "width": 300,
  "height": 160,
  "html": "<!--\n  Виджет с настройками. Параметры описаны на вкладке «Параметры»,\n  значения приходят в desk.settings, изменения — в desk.onSettings(cb).\n-->\n<style>\n  body { font-family: -apple-system, \"Segoe UI\", sans-serif; height: 100vh;\n         display: grid; place-items: center; text-align: center; }\n  #title { font-weight: 700; }\n</style>\n<div><div id=\"title\"></div><div id=\"sub\" style=\"opacity:.6\"></div></div>\n<script>\n  function apply(s) {\n    title.textContent = s.text;\n    title.style.fontSize = s.size + 'px';\n    document.body.style.color = s.color;\n    sub.style.display = s.subtitle ? '' : 'none';\n    sub.textContent = 'настройте меня в «На рабочем столе»';\n  }\n  apply(desk.settings);\n  desk.onSettings(apply);\n</script>",
  "settings": [
   {
    "key": "text",
    "type": "text",
    "label": "Текст",
    "default": "Привет!"
   },
   {
    "key": "size",
    "type": "range",
    "label": "Размер",
    "default": 40,
    "min": 12,
    "max": 96,
    "step": 1
   },
   {
    "key": "color",
    "type": "color",
    "label": "Цвет",
    "default": "#ffffff"
   },
   {
    "key": "subtitle",
    "type": "toggle",
    "label": "Подпись",
    "default": true
   }
  ]
 }
];
