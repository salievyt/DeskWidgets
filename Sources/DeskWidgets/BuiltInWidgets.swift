import Foundation

enum BuiltInWidgets {
    static let baseCSS = #"""
<style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",sans-serif;color:#fff;-webkit-user-select:none;cursor:default;-webkit-font-smoothing:antialiased;overflow:hidden}
.muted{opacity:.6}
button{font:inherit;color:inherit;border:0;background:rgba(255,255,255,.14);border-radius:10px;padding:6px 12px;cursor:pointer;transition:background .15s}
button:hover{background:rgba(255,255,255,.24)}
input,textarea{font:inherit;color:inherit;background:rgba(255,255,255,.12);border:0;border-radius:8px;outline:none;padding:6px 9px;-webkit-user-select:text}
input::placeholder{color:rgba(255,255,255,.45)}
.label{font-size:11px;text-transform:uppercase;letter-spacing:.8px;opacity:.55;font-weight:600}
.hidden{display:none!important}
</style>
"""#

    private static func make(_ id: String, _ name: String, _ summary: String, icon: String, category: String,
                             w: Double, h: Double, bg: WidgetBackground = .glass, radius: Double = 22,
                             _ body: String) -> WidgetDefinition {
        WidgetDefinition(
            manifest: WidgetManifest(id: "builtin.\(id)", name: name, summary: summary, icon: icon,
                                     category: category, width: w, height: h, background: bg,
                                     cornerRadius: radius, author: "DeskWidgets"),
            html: "<!doctype html><meta charset=\"utf-8\">\n" + baseCSS + body,
            isBuiltIn: true, folder: nil)
    }

    static let categories = ["Время", "Система", "Продуктивность", "Информация"]

    static let all: [WidgetDefinition] = [
        minimal, digitalClock, analogClock, worldClock, calendar, weather, system,
        note, todo, pomodoro, countdown, progress, quote,
    ]

    // MARK: - Время

    static let minimal: WidgetDefinition = {
        var d = make("minimal", "Минимал", "Крупный день недели, дата и время прямо на обоях. Шрифт, цвет и разрядка настраиваются", icon: "textformat",
                     category: "Время", w: 900, h: 240, bg: .none, radius: 0, #"""
<style>
@import url('https://fonts.googleapis.com/css2?family=Michroma&family=Syncopate:wght@400;700&family=Montserrat:wght@100;200;300;400;600&family=Poiret+One&family=Orbitron:wght@400;600&family=Raleway:wght@100;200;300;400&family=Comfortaa:wght@300;400&family=Cinzel:wght@400;600&display=swap');
body{height:100vh;display:flex;flex-direction:column;justify-content:center;padding:0 24px}
#day{line-height:1.05;white-space:nowrap}
#date,#time{white-space:nowrap}
#date{margin-top:.9em}
#time{margin-top:.55em}
</style>
<div id="day"></div>
<div id="date"></div>
<div id="time"></div>
<script>
const D = { lang: 'en', font: 'Michroma', weight: 400, size: 64, spacing: 0.5, color: '#ffffff', opacity: 0.95,
            glow: 10, shadow: true, align: 'center', showDate: true, showTime: true, h24: true, timeStyle: 'dashes',
            smallSize: 14 };
let s = { ...D, ...(desk.settings || {}) };

function apply() {
  const b = document.body.style;
  b.alignItems = s.align === 'left' ? 'flex-start' : s.align === 'right' ? 'flex-end' : 'center';
  b.textAlign = s.align;
  b.color = s.color;
  b.opacity = s.opacity;
  b.fontFamily = `"${s.font}", "Avenir Next", "Futura", sans-serif`;
  const glow = s.glow > 0 ? `0 0 ${s.glow}px ${s.color}88` : '';
  const shadow = s.shadow ? '0 2px 14px rgba(0,0,0,.45)' : '';
  b.textShadow = [glow, shadow].filter(Boolean).join(', ') || 'none';
  Object.assign(day.style, { fontSize: s.size + 'px', fontWeight: s.weight, letterSpacing: s.spacing + 'em',
    paddingLeft: s.align === 'center' ? s.spacing + 'em' : '0', marginRight: s.align === 'right' ? -s.spacing + 'em' : '0' });
  for (const el of [date, time]) Object.assign(el.style, { fontSize: s.smallSize + 'px', letterSpacing: '.18em', fontWeight: Math.min(600, s.weight + 100) });
  date.style.display = s.showDate ? '' : 'none';
  time.style.display = s.showTime ? '' : 'none';
}

// Shrink the weekday if it doesn't fit the widget width.
function fit() {
  day.style.fontSize = s.size + 'px';
  const avail = innerWidth - 48;
  if (day.scrollWidth > avail) day.style.fontSize = Math.max(12, s.size * avail / day.scrollWidth) + 'px';
}

function render() {
  const n = new Date();
  const loc = s.lang === 'ru' ? 'ru-RU' : 'en-GB';
  day.textContent = n.toLocaleDateString(loc, { weekday: 'long' }).toUpperCase();
  const month = n.toLocaleDateString(loc, { day: 'numeric', month: 'long' }).replace(/\d+\s*/, '').toUpperCase();
  date.textContent = `${n.getDate()} ${month}, ${n.getFullYear()}.`;
  let t = n.toLocaleTimeString(s.h24 ? 'ru-RU' : 'en-US', { hour: '2-digit', minute: '2-digit', hour12: !s.h24 });
  time.textContent = s.timeStyle === 'dashes' ? `- ${t} -` : s.timeStyle === 'dots' ? `· ${t} ·` : t;
  fit();
}
document.fonts && document.fonts.addEventListener('loadingdone', fit);

desk.onSettings((v) => { s = { ...D, ...v }; apply(); render(); });
apply(); render(); setInterval(render, 1000);
</script>

"""#)
        d.manifest.settings = (try? JSONDecoder().decode([WidgetSettingField].self, from: Data(#"""
[{"key": "font", "type": "select", "label": "Шрифт", "default": "Michroma", "options": [["Michroma", "Michroma"], ["Syncopate", "Syncopate"], ["Orbitron", "Orbitron"], ["Montserrat", "Montserrat"], ["Raleway", "Raleway"], ["Poiret One", "Poiret One"], ["Comfortaa", "Comfortaa"], ["Cinzel", "Cinzel"], ["Futura", "Futura (системный)"], ["Avenir Next", "Avenir Next (системный)"], ["Helvetica Neue", "Helvetica Neue (системный)"], ["Didot", "Didot (системный)"], ["Courier New", "Courier New"]]}, {"key": "weight", "type": "range", "label": "Толщина", "default": 400, "min": 100, "max": 900, "step": 100}, {"key": "size", "type": "range", "label": "Размер дня недели", "default": 64, "min": 20, "max": 160, "step": 1}, {"key": "smallSize", "type": "range", "label": "Размер даты и времени", "default": 14, "min": 8, "max": 48, "step": 1}, {"key": "spacing", "type": "range", "label": "Разрядка букв", "default": 0.5, "min": 0, "max": 1.5, "step": 0.05}, {"key": "color", "type": "color", "label": "Цвет", "default": "#ffffff"}, {"key": "opacity", "type": "range", "label": "Непрозрачность", "default": 0.95, "min": 0.2, "max": 1, "step": 0.05}, {"key": "glow", "type": "range", "label": "Свечение", "default": 10, "min": 0, "max": 40, "step": 1}, {"key": "shadow", "type": "toggle", "label": "Тень для читаемости", "default": true}, {"key": "align", "type": "select", "label": "Выравнивание", "default": "center", "options": [["left", "По левому краю"], ["center", "По центру"], ["right", "По правому краю"]]}, {"key": "lang", "type": "select", "label": "Язык", "default": "en", "options": [["en", "English"], ["ru", "Русский"]]}, {"key": "showDate", "type": "toggle", "label": "Показывать дату", "default": true}, {"key": "showTime", "type": "toggle", "label": "Показывать время", "default": true}, {"key": "h24", "type": "toggle", "label": "24-часовой формат", "default": true}, {"key": "timeStyle", "type": "select", "label": "Оформление времени", "default": "dashes", "options": [["dashes", "- 20:44 -"], ["dots", "· 20:44 ·"], ["plain", "20:44"]]}]
"""#.utf8))) ?? []
        return d
    }()

    static let digitalClock = make("clock", "Часы", "Крупное время с секундами и датой", icon: "clock.fill",
                                   category: "Время", w: 320, h: 150, #"""
<style>
body{display:flex;flex-direction:column;justify-content:center;padding:0 26px}
.t{font-size:66px;font-weight:200;letter-spacing:-2px;font-variant-numeric:tabular-nums;line-height:1}
.s{font-size:28px;opacity:.45;font-weight:300;letter-spacing:0}
.d{margin-top:10px;font-size:14px;opacity:.75;letter-spacing:.2px}
.d::first-letter{text-transform:uppercase}
</style>
<div class="t"><span id="hm"></span><span class="s" id="sec"></span></div>
<div class="d" id="d"></div>
<script>
function tick(){const n=new Date();
hm.textContent=n.toLocaleTimeString('ru-RU',{hour:'2-digit',minute:'2-digit'});
sec.textContent=':'+String(n.getSeconds()).padStart(2,'0');
d.textContent=n.toLocaleDateString('ru-RU',{weekday:'long',day:'numeric',month:'long'})}
tick();setInterval(tick,1000)
</script>
"""#)

    static let analogClock = make("analog", "Аналоговые часы", "Классический циферблат с плавной секундной стрелкой",
                                  icon: "clock.circle.fill", category: "Время", w: 210, h: 210, radius: 105, #"""
<style>
svg{width:100%;height:100%;display:block}
.hand{stroke-linecap:round}
</style>
<svg viewBox="0 0 200 200">
  <g id="ticks"></g><g id="nums"></g>
  <line id="hh" x1="100" y1="100" x2="100" y2="56" class="hand" stroke="#fff" stroke-width="6"/>
  <line id="mm" x1="100" y1="100" x2="100" y2="32" class="hand" stroke="#fff" stroke-width="4"/>
  <line id="ss" x1="100" y1="118" x2="100" y2="24" class="hand" stroke="#ff9f0a" stroke-width="1.6"/>
  <circle cx="100" cy="100" r="4.5" fill="#ff9f0a"/><circle cx="100" cy="100" r="1.6" fill="#222"/>
</svg>
<script>
const NS='http://www.w3.org/2000/svg';
for(let i=0;i<60;i++){const a=i*6*Math.PI/180,big=i%5===0,r1=big?80:84,r2=89;
 const l=document.createElementNS(NS,'line');
 l.setAttribute('x1',100+r1*Math.sin(a));l.setAttribute('y1',100-r1*Math.cos(a));
 l.setAttribute('x2',100+r2*Math.sin(a));l.setAttribute('y2',100-r2*Math.cos(a));
 l.setAttribute('stroke',big?'#fff':'rgba(255,255,255,.35)');l.setAttribute('stroke-width',big?2.5:1);l.setAttribute('stroke-linecap','round');
 ticks.appendChild(l)}
for(let i=1;i<=12;i++){const a=i*30*Math.PI/180,t=document.createElementNS(NS,'text');
 t.setAttribute('x',100+67*Math.sin(a));t.setAttribute('y',100-67*Math.cos(a)+5);
 t.setAttribute('text-anchor','middle');t.setAttribute('fill','#fff');t.setAttribute('font-size','14');
 t.setAttribute('font-weight','500');t.setAttribute('font-family','-apple-system');t.textContent=i;nums.appendChild(t)}
const rot=(el,a)=>el.setAttribute('transform',`rotate(${a} 100 100)`);
function frame(){const n=new Date(),s=n.getSeconds()+n.getMilliseconds()/1000,m=n.getMinutes()+s/60,h=n.getHours()%12+m/60;
 rot(ss,s*6);rot(mm,m*6);rot(hh,h*30);requestAnimationFrame(frame)}
frame()
</script>
"""#)

    static let worldClock = make("world", "Мировое время", "Время в крупных городах мира", icon: "globe",
                                 category: "Время", w: 300, h: 236, #"""
<style>
.w{padding:14px 18px}
.row{display:flex;align-items:center;justify-content:space-between;padding:7px 0;border-bottom:1px solid rgba(255,255,255,.09)}
.row:last-child{border:0}
.c{font-size:14px;font-weight:600}.c small{display:block;font-weight:400;opacity:.55;font-size:11px;margin-top:1px}
.t{font-size:24px;font-weight:300;font-variant-numeric:tabular-nums}
.e{margin-right:10px;font-size:16px}
.l{display:flex;align-items:center}
</style>
<div class="w" id="list"></div>
<script>
const C=[['Москва','Europe/Moscow'],['Лондон','Europe/London'],['Нью-Йорк','America/New_York'],['Токио','Asia/Tokyo'],['Дубай','Asia/Dubai']];
const at=tz=>new Date(new Date().toLocaleString('en-US',tz?{timeZone:tz}:{}));
function render(){const here=at();list.innerHTML=C.map(([n,tz])=>{const d=at(tz),diff=Math.round((d-here)/36e5),h=d.getHours();
 const rel=diff===0?'как у вас':(diff>0?'+':'−')+Math.abs(diff)+' ч';
 return `<div class="row"><div class="l"><span class="e">${h>=7&&h<20?'☀️':'🌙'}</span><div class="c">${n}<small>${rel}</small></div></div><div class="t">${d.toLocaleTimeString('ru-RU',{hour:'2-digit',minute:'2-digit'})}</div></div>`}).join('')}
render();setInterval(render,10000)
</script>
"""#)

    static let calendar = make("calendar", "Календарь", "Месяц с подсветкой сегодняшнего дня и навигацией",
                               icon: "calendar", category: "Время", w: 300, h: 300, #"""
<style>
.wrap{padding:16px 18px}
.head{display:flex;justify-content:space-between;align-items:center;margin-bottom:8px}
.m{font-size:20px;font-weight:700;color:#ff6961}
.m::first-letter{text-transform:uppercase}
.y{font-size:20px;font-weight:300;opacity:.7;margin-left:4px}
.nav button{padding:2px 9px;margin-left:3px;font-size:15px}
.grid{display:grid;grid-template-columns:repeat(7,1fr);text-align:center;gap:2px}
#wd div{font-size:10px;font-weight:700;opacity:.45;padding:4px 0}
#days div{font-size:13px;height:32px;line-height:32px;border-radius:50%;font-variant-numeric:tabular-nums;margin:0 auto;width:32px}
#days .o{opacity:.22}#days .we{opacity:.6}
#days .t{background:#ff453a;font-weight:700;opacity:1}
</style>
<div class="wrap">
 <div class="head"><div><span id="month" class="m"></span><span id="year" class="y"></span></div>
 <div class="nav"><button id="prev">‹</button><button id="today">●</button><button id="next">›</button></div></div>
 <div class="grid" id="wd"></div><div class="grid" id="days"></div>
</div>
<script>
let view=new Date();view.setDate(1);
wd.innerHTML=['Пн','Вт','Ср','Чт','Пт','Сб','Вс'].map(w=>`<div>${w}</div>`).join('');
function render(){const y=view.getFullYear(),m=view.getMonth();
 month.textContent=view.toLocaleDateString('ru-RU',{month:'long'});year.textContent=y;
 const first=(new Date(y,m,1).getDay()+6)%7,dim=new Date(y,m+1,0).getDate(),pd=new Date(y,m,0).getDate(),now=new Date();let h='';
 for(let i=0;i<42;i++){let d,c='';const k=i-first+1;
  if(k<1){d=pd+k;c='o'}else if(k>dim){d=k-dim;c='o'}else{d=k;
   if(y===now.getFullYear()&&m===now.getMonth()&&d===now.getDate())c='t';else if(i%7>4)c='we'}
  h+=`<div class="${c}">${d}</div>`}
 days.innerHTML=h}
prev.onclick=()=>{view.setMonth(view.getMonth()-1);render()};
next.onclick=()=>{view.setMonth(view.getMonth()+1);render()};
today.onclick=()=>{view=new Date();view.setDate(1);render()};
render();setInterval(render,60000)
</script>
"""#)

    // MARK: - Информация

    static let weather = make("weather", "Погода", "Текущая погода и прогноз на 3 дня. Нажмите на город, чтобы сменить",
                              icon: "cloud.sun.fill", category: "Информация", w: 300, h: 236, #"""
<style>
.w{padding:16px 18px}
.top{display:flex;justify-content:space-between;align-items:flex-start}
.city{font-weight:700;font-size:15px;cursor:pointer}
.city:hover{text-decoration:underline}
.desc{font-size:13px;margin-top:2px}
.icon{font-size:40px;line-height:1}
.temp{font-size:54px;font-weight:200;margin-top:-2px;letter-spacing:-1px;line-height:1.05}
.small{font-size:12px}
.days{display:flex;justify-content:space-between;margin-top:12px;border-top:1px solid rgba(255,255,255,.14);padding-top:10px}
.days div{text-align:center;font-size:12px;flex:1}
.days b{display:block;font-size:20px;margin:3px 0;font-weight:400}
.days div span:first-child::first-letter{text-transform:uppercase}
#inp{position:absolute;left:14px;right:14px;top:12px}
</style>
<div class="w">
 <div class="top"><div><div id="city" class="city" title="Нажмите, чтобы сменить город">…</div><div id="desc" class="desc muted"></div></div><div id="icon" class="icon"></div></div>
 <div class="temp" id="temp">--°</div>
 <div class="muted small" id="extra"></div>
 <div class="days" id="days"></div>
</div>
<input id="inp" class="hidden" placeholder="Введите город и нажмите Enter">
<script>
const CODES={0:['☀️','Ясно'],1:['🌤','Малооблачно'],2:['⛅️','Переменная облачность'],3:['☁️','Пасмурно'],45:['🌫','Туман'],48:['🌫','Изморозь'],51:['🌦','Лёгкая морось'],53:['🌦','Морось'],55:['🌧','Сильная морось'],56:['🌧','Ледяная морось'],57:['🌧','Ледяная морось'],61:['🌦','Небольшой дождь'],63:['🌧','Дождь'],65:['🌧','Сильный дождь'],66:['🌧','Ледяной дождь'],67:['🌧','Ледяной дождь'],71:['🌨','Небольшой снег'],73:['🌨','Снег'],75:['❄️','Снегопад'],77:['🌨','Снежные зёрна'],80:['🌦','Ливень'],81:['🌧','Ливень'],82:['⛈','Сильный ливень'],85:['🌨','Снежный заряд'],86:['❄️','Снежный заряд'],95:['⛈','Гроза'],96:['⛈','Гроза с градом'],99:['⛈','Гроза с градом']};
const c=k=>CODES[k]||['🌡','—'];
async function load(){
 const name=await desk.storage.get('city','Москва');city.textContent=name;
 try{
  const g=await(await fetch('https://geocoding-api.open-meteo.com/v1/search?count=1&language=ru&name='+encodeURIComponent(name))).json();
  if(!g.results||!g.results.length){desc.textContent='Город не найден';return}
  const p=g.results[0];city.textContent=p.name;
  const u=`https://api.open-meteo.com/v1/forecast?latitude=${p.latitude}&longitude=${p.longitude}&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=4&wind_speed_unit=ms`;
  const w=await(await fetch(u)).json(),cur=w.current,[e,t]=c(cur.weather_code);
  temp.textContent=Math.round(cur.temperature_2m)+'°';icon.textContent=e;desc.textContent=t;
  extra.textContent=`Ощущается ${Math.round(cur.apparent_temperature)}° · ветер ${Math.round(cur.wind_speed_10m)} м/с · ${cur.relative_humidity_2m}%`;
  days.innerHTML=w.daily.time.slice(1).map((d,i)=>`<div><span class="muted">${new Date(d+'T12:00').toLocaleDateString('ru-RU',{weekday:'short'})}</span><b>${c(w.daily.weather_code[i+1])[0]}</b>${Math.round(w.daily.temperature_2m_max[i+1])}° <span class="muted">${Math.round(w.daily.temperature_2m_min[i+1])}°</span></div>`).join('');
 }catch(err){desc.textContent='Нет соединения'}
}
city.onclick=()=>{inp.classList.remove('hidden');inp.value='';inp.focus()};
inp.onblur=()=>inp.classList.add('hidden');
inp.onkeydown=async e=>{if(e.key==='Enter'&&inp.value.trim()){await desk.storage.set('city',inp.value.trim());inp.blur();load()}if(e.key==='Escape')inp.blur()};
load();setInterval(load,15*60*1000)
</script>
"""#)

    static let system = make("system", "Монитор системы", "Процессор, память, диск и батарея в реальном времени",
                             icon: "cpu", category: "Система", w: 340, h: 156, #"""
<style>
.s{padding:16px 18px}
.row{display:flex;justify-content:space-between}
.it{text-align:center;width:68px}
.ring{position:relative;width:64px;height:64px;margin:auto}
.ring svg{width:64px;height:64px;transform:rotate(-90deg)}
.ring .v{position:absolute;inset:0;display:grid;place-items:center;font-size:13px;font-weight:700;font-variant-numeric:tabular-nums}
.l{font-size:11px;opacity:.6;margin-top:5px;font-weight:500}
circle{fill:none;stroke-width:7}.bg{stroke:rgba(255,255,255,.12)}
.fg{stroke-linecap:round;transition:stroke-dashoffset .6s ease}
.foot{font-size:11px;margin-top:12px;display:flex;justify-content:space-between}
</style>
<div class="s"><div class="row" id="row"></div><div class="foot muted" id="foot"></div></div>
<script>
const items=[['cpu','CPU','#64d2ff'],['mem','Память','#30d158'],['disk','Диск','#ffd60a'],['bat','Батарея','#ff9f0a']];
const R=26,L=2*Math.PI*R;
row.innerHTML=items.map(([id,l,col])=>`<div class="it"><div class="ring"><svg viewBox="0 0 64 64"><circle class="bg" cx="32" cy="32" r="${R}"/><circle class="fg" id="${id}c" cx="32" cy="32" r="${R}" stroke="${col}" stroke-dasharray="${L}" stroke-dashoffset="${L}"/></svg><div class="v" id="${id}v">–</div></div><div class="l">${l}</div></div>`).join('');
function set(id,p,txt){document.getElementById(id+'c').style.strokeDashoffset=L*(1-Math.min(100,Math.max(0,p))/100);document.getElementById(id+'v').textContent=txt??Math.round(p)+'%'}
const gb=b=>(b/1073741824).toFixed(1);
const up=s=>{const d=Math.floor(s/86400),h=Math.floor(s%86400/3600),m=Math.floor(s%3600/60);return(d?d+' д ':'')+h+' ч '+m+' мин'};
async function tick(){const s=await desk.system();
 set('cpu',s.cpu);set('mem',s.memory.percent);set('disk',s.disk.percent);
 if(s.battery)set('bat',s.battery.percent,(s.battery.charging?'⚡':'')+Math.round(s.battery.percent)+'%');else set('bat',100,'AC');
 foot.innerHTML=`<span>RAM ${gb(s.memory.used)} из ${gb(s.memory.total)} ГБ</span><span>работает ${up(s.uptime)}</span>`}
tick();setInterval(tick,2000)
</script>
"""#)

    static let quote = make("quote", "Цитата дня", "Новая цитата каждый день. Нажмите, чтобы показать следующую",
                            icon: "quote.opening", category: "Информация", w: 340, h: 170, #"""
<style>
.q{padding:20px 24px;height:100%;display:flex;flex-direction:column;justify-content:center;cursor:pointer;transition:opacity .3s}
.mark{font-family:"New York",Georgia,serif;font-size:46px;line-height:.6;opacity:.35;height:20px}
.t{font-family:"New York",Georgia,serif;font-size:18px;line-height:1.35;font-style:italic}
.a{margin-top:10px;font-size:12px;opacity:.6;font-weight:600;letter-spacing:.3px}
</style>
<div class="q" id="q"><div class="mark">“</div><div class="t" id="t"></div><div class="a" id="a"></div></div>
<script>
const Q=[['Краткость — сестра таланта.','Антон Чехов'],['Рукописи не горят.','Михаил Булгаков'],['Красота спасёт мир.','Фёдор Достоевский'],
['Простота — высшая степень изощрённости.','Леонардо да Винчи'],['Воображение важнее знания.','Альберт Эйнштейн'],
['Жизнь — это то, что с тобой происходит, пока ты строишь другие планы.','Джон Леннон'],
['Единственный способ делать великие дела — любить то, что вы делаете.','Стив Джобс'],['Оставайтесь голодными. Оставайтесь безрассудными.','Стив Джобс'],
['Лучший способ предсказать будущее — создать его.','Питер Друкер'],['Мы — то, что мы постоянно делаем.','Уилл Дюрант'],
['Не ошибается тот, кто ничего не делает.','Пословица'],['Дорогу осилит идущий.','Пословица'],
['Делай что должно, и будь что будет.','Марк Аврелий'],['Познай самого себя.','Надпись в храме Аполлона в Дельфах']];
let i=Math.floor(Date.now()/864e5)%Q.length;
function show(){q.style.opacity=0;setTimeout(()=>{t.textContent=Q[i][0];a.textContent='— '+Q[i][1];q.style.opacity=1},200)}
q.onclick=()=>{i=(i+1)%Q.length;show()};show()
</script>
"""#)

    // MARK: - Продуктивность

    static let note = make("note", "Заметка", "Стикер для быстрых записей — текст сохраняется автоматически",
                           icon: "note.text", category: "Продуктивность", w: 260, h: 250, bg: .none, radius: 18, #"""
<style>
body{background:linear-gradient(160deg,#fff1a8,#ffd84d);color:#4a3a00;border-radius:18px}
.n{display:flex;flex-direction:column;height:100%;padding:14px 16px}
.h{font-weight:700;font-size:12px;display:flex;justify-content:space-between;opacity:.6;text-transform:uppercase;letter-spacing:.6px}
.st{font-weight:500;text-transform:none;letter-spacing:0}
textarea{flex:1;background:transparent;resize:none;padding:8px 0 0;font-size:16px;line-height:1.45;color:#3d3000;font-family:"Noteworthy","Marker Felt",-apple-system;border-radius:0}
textarea::placeholder{color:rgba(61,48,0,.4)}
</style>
<div class="n"><div class="h"><span>Заметка</span><span id="st" class="st"></span></div><textarea id="t" placeholder="Напишите что-нибудь…"></textarea></div>
<script>
desk.storage.get('text','').then(v=>t.value=v);let to;
t.oninput=()=>{st.textContent='…';clearTimeout(to);to=setTimeout(async()=>{await desk.storage.set('text',t.value);st.textContent='сохранено ✓'},400)}
</script>
"""#)

    static let todo = make("todo", "Список дел", "Задачи с отметками выполнения — сохраняются между запусками",
                           icon: "checklist", category: "Продуктивность", w: 290, h: 320, #"""
<style>
.w{display:flex;flex-direction:column;height:100%;padding:16px 16px 14px}
.h{display:flex;justify-content:space-between;align-items:baseline;margin-bottom:8px}
.h b{font-size:20px;color:#0a84ff}
.list{flex:1;overflow-y:auto;margin:0 -4px}
.list::-webkit-scrollbar{display:none}
.it{display:flex;align-items:center;gap:10px;padding:7px 4px;border-radius:8px;font-size:14px}
.it:hover{background:rgba(255,255,255,.06)}
.cb{width:18px;height:18px;border-radius:50%;border:1.5px solid rgba(255,255,255,.5);flex:none;cursor:pointer;display:grid;place-items:center;font-size:11px}
.done .cb{background:#0a84ff;border-color:#0a84ff}
.done .tx{opacity:.4;text-decoration:line-through}
.tx{flex:1;word-break:break-word}
.x{opacity:0;cursor:pointer;font-size:13px;padding:0 4px}
.it:hover .x{opacity:.5}
.empty{opacity:.4;font-size:13px;text-align:center;margin-top:30px}
input{width:100%;margin-top:8px}
</style>
<div class="w">
 <div class="h"><b>Задачи</b><span class="muted" id="cnt"></span></div>
 <div class="list" id="list"></div>
 <input id="inp" placeholder="+ Новая задача и Enter">
</div>
<script>
let items=[];
const esc=s=>s.replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
function save(){desk.storage.set('items',items)}
function render(){const left=items.filter(i=>!i.done).length;cnt.textContent=items.length?`${left} из ${items.length}`:'';
 list.innerHTML=items.length?items.map((it,k)=>`<div class="it ${it.done?'done':''}"><div class="cb" data-k="${k}">${it.done?'✓':''}</div><div class="tx">${esc(it.t)}</div><div class="x" data-x="${k}">✕</div></div>`).join(''):'<div class="empty">Пока пусто — добавьте первую задачу</div>'}
list.onclick=e=>{const k=e.target.dataset.k,x=e.target.dataset.x;
 if(k!==undefined){items[k].done=!items[k].done;save();render()}
 if(x!==undefined){items.splice(x,1);save();render()}};
inp.onkeydown=e=>{if(e.key==='Enter'&&inp.value.trim()){items.push({t:inp.value.trim(),done:false});inp.value='';save();render()}};
desk.storage.get('items',[]).then(v=>{items=v;render()})
</script>
"""#)

    static let pomodoro = make("pomodoro", "Помодоро", "Таймер фокуса 25/5 минут со звуковым сигналом",
                               icon: "timer", category: "Продуктивность", w: 250, h: 270, #"""
<style>
.p{display:flex;flex-direction:column;align-items:center;padding:14px 16px;height:100%}
.mode{display:flex;gap:4px;background:rgba(255,255,255,.08);padding:3px;border-radius:10px}
.mode button{padding:4px 12px;font-size:12px;background:transparent;border-radius:8px}
.mode button.on{background:rgba(255,255,255,.2)}
.ring{position:relative;width:140px;height:140px;margin:12px 0 10px}
.ring svg{width:100%;height:100%;transform:rotate(-90deg)}
circle{fill:none;stroke-width:8}.bg{stroke:rgba(255,255,255,.1)}
.fg{stroke-linecap:round;transition:stroke .3s}
.time{position:absolute;inset:0;display:grid;place-items:center;font-size:34px;font-weight:300;font-variant-numeric:tabular-nums}
.ctl{display:flex;gap:6px}
#go{min-width:96px;background:#ff453a;font-weight:600}
#go:hover{filter:brightness(1.1)}
.sess{font-size:11px;margin-top:8px}
</style>
<div class="p">
 <div class="mode"><button data-m="work" class="on">Фокус</button><button data-m="break">Перерыв</button></div>
 <div class="ring"><svg viewBox="0 0 120 120"><circle class="bg" cx="60" cy="60" r="52"/><circle id="arc" class="fg" cx="60" cy="60" r="52"/></svg><div class="time" id="time">25:00</div></div>
 <div class="ctl"><button id="go">Старт</button><button id="rs">↺</button></div>
 <div class="sess muted" id="sess"></div>
</div>
<script>
const D={work:25*60,break:5*60},C=2*Math.PI*52;let mode='work',left=D.work,run=false,end=0,done=0;
arc.style.strokeDasharray=C;
const today=()=>new Date().toDateString();
const fmt=s=>String(Math.floor(s/60)).padStart(2,'0')+':'+String(Math.floor(s%60)).padStart(2,'0');
function draw(){time.textContent=fmt(Math.ceil(left));arc.style.strokeDashoffset=C*(1-left/D[mode]);
 const col=mode==='work'?'#ff453a':'#30d158';arc.style.stroke=col;go.style.background=col;go.textContent=run?'Пауза':'Старт';
 sess.textContent='Сессий сегодня: '+done}
function beep(){const a=new AudioContext();[0,.3,.6].forEach(t=>{const o=a.createOscillator(),g=a.createGain();o.frequency.value=880;o.connect(g);g.connect(a.destination);
 g.gain.setValueAtTime(.25,a.currentTime+t);g.gain.exponentialRampToValueAtTime(.001,a.currentTime+t+.25);o.start(a.currentTime+t);o.stop(a.currentTime+t+.27)})}
function setMode(m){mode=m;left=D[m];run=false;document.querySelectorAll('[data-m]').forEach(b=>b.classList.toggle('on',b.dataset.m===m));draw()}
setInterval(()=>{if(!run)return;left=Math.max(0,(end-Date.now())/1000);
 if(left<=0){beep();if(mode==='work'){done++;desk.storage.set('sessions',{day:today(),n:done})}setMode(mode==='work'?'break':'work');return}draw()},250);
go.onclick=()=>{run=!run;if(run)end=Date.now()+left*1000;draw()};
rs.onclick=()=>setMode(mode);
document.querySelectorAll('[data-m]').forEach(b=>b.onclick=()=>setMode(b.dataset.m));
desk.storage.get('sessions',null).then(s=>{if(s&&s.day===today())done=s.n;draw()});draw()
</script>
"""#)

    static let countdown = make("countdown", "Обратный отсчёт", "Сколько осталось до важного события. Нажмите, чтобы настроить",
                                icon: "hourglass", category: "Продуктивность", w: 330, h: 160, #"""
<style>
.c{padding:16px 20px;height:100%;display:flex;flex-direction:column;justify-content:center;cursor:pointer}
.t{font-size:15px;font-weight:700;margin-bottom:10px}
.row{display:flex;gap:8px}
.u{flex:1;text-align:center;background:rgba(255,255,255,.08);border-radius:12px;padding:8px 0}
.u b{display:block;font-size:30px;font-weight:600;font-variant-numeric:tabular-nums;background:linear-gradient(180deg,#fff,#ffb3c7);-webkit-background-clip:text;color:transparent}
.u span{font-size:10px;opacity:.6;text-transform:uppercase;letter-spacing:.6px}
.d{font-size:11px;margin-top:8px}
.edit{position:absolute;inset:0;padding:16px 20px;display:flex;flex-direction:column;gap:8px;background:rgba(20,20,30,.6)}
.edit div{display:flex;gap:8px}
</style>
<div class="c" id="box"><div class="t" id="title"></div><div class="row" id="row"></div><div class="d muted" id="dt"></div></div>
<div class="edit hidden" id="edit"><input id="ti" placeholder="Название события"><input id="di" type="datetime-local"><div><button id="sv" style="flex:1;background:#0a84ff">Сохранить</button><button id="cn">Отмена</button></div></div>
<script>
const ny=()=>{const n=new Date();return new Date(n.getFullYear()+1,0,1).toISOString()};
let cfg={title:'Новый год 🎄',date:ny()};
const pl=(n,f)=>{n=Math.abs(n)%100;const a=n%10;if(n>10&&n<20)return f[2];if(a>1&&a<5)return f[1];if(a===1)return f[0];return f[2]};
const F=[['день','дня','дней'],['час','часа','часов'],['минута','минуты','минут'],['секунда','секунды','секунд']];
function render(){const target=new Date(cfg.date);let s=Math.max(0,Math.floor((target-Date.now())/1000));
 const v=[Math.floor(s/86400),Math.floor(s%86400/3600),Math.floor(s%3600/60),s%60];
 title.textContent=cfg.title;dt.textContent=target.toLocaleString('ru-RU',{day:'numeric',month:'long',year:'numeric',hour:'2-digit',minute:'2-digit'});
 row.innerHTML=v.map((n,i)=>`<div class="u"><b>${String(n).padStart(i?2:1,'0')}</b><span>${pl(n,F[i])}</span></div>`).join('')}
const local=iso=>{const d=new Date(iso);d.setMinutes(d.getMinutes()-d.getTimezoneOffset());return d.toISOString().slice(0,16)};
box.onclick=()=>{ti.value=cfg.title;di.value=local(cfg.date);edit.classList.remove('hidden');ti.focus()};
cn.onclick=()=>edit.classList.add('hidden');
sv.onclick=()=>{if(di.value){cfg={title:ti.value||'Событие',date:new Date(di.value).toISOString()};desk.storage.set('cfg',cfg)}edit.classList.add('hidden');render()};
desk.storage.get('cfg',null).then(c=>{if(c)cfg=c;render()});setInterval(render,1000);render()
</script>
"""#)

    static let progress = make("progress", "Прогресс времени", "Сколько прошло от дня, недели, месяца и года",
                               icon: "chart.bar.fill", category: "Время", w: 300, h: 196, #"""
<style>
.w{padding:16px 20px}
.r{margin-bottom:11px}
.top{display:flex;justify-content:space-between;font-size:12px;margin-bottom:5px}
.top b{font-weight:600}.top span{font-variant-numeric:tabular-nums;opacity:.7}
.bar{height:8px;border-radius:4px;background:rgba(255,255,255,.1);overflow:hidden}
.fill{height:100%;border-radius:4px;transition:width .8s ease}
</style>
<div class="w" id="w"></div>
<script>
const G=['linear-gradient(90deg,#64d2ff,#0a84ff)','linear-gradient(90deg,#5ee7a3,#30d158)','linear-gradient(90deg,#ffd60a,#ff9f0a)','linear-gradient(90deg,#ff6ea8,#bf5af2)'];
function render(){const n=new Date(),y=n.getFullYear(),m=n.getMonth();
 const day=new Date(y,m,n.getDate()),wk=new Date(day);wk.setDate(day.getDate()-(day.getDay()+6)%7);
 const p=(a,b)=>(n-a)/(b-a)*100;
 const rows=[['День',p(day,new Date(y,m,n.getDate()+1))],['Неделя',p(wk,new Date(wk.getFullYear(),wk.getMonth(),wk.getDate()+7))],
  ['Месяц',p(new Date(y,m,1),new Date(y,m+1,1))],['Год '+y,p(new Date(y,0,1),new Date(y+1,0,1))]];
 w.innerHTML=rows.map(([l,v],i)=>`<div class="r"><div class="top"><b>${l}</b><span>${v.toFixed(1)}%</span></div><div class="bar"><div class="fill" style="width:${v}%;background:${G[i]}"></div></div></div>`).join('')}
render();setInterval(render,30000)
</script>
"""#)
}
