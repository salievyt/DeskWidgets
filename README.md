# DeskWidgets

Виджеты для рабочего стола на **HTML, CSS и JavaScript** — для **macOS, Windows и Linux**.

Ставьте готовые виджеты из галереи или пишите свои во встроенном редакторе с живым предпросмотром. Виджеты живут прямо на рабочем столе, прилипают друг к другу при перетаскивании и настраиваются без единой строчки кода.

## Возможности

- **Галерея из 13 виджетов**: «Минимал» (крупный день недели на обоях), часы, аналоговые часы, мировое время, календарь, погода, монитор системы, заметка, список дел, помодоро, обратный отсчёт, прогресс времени, цитата дня.
- **Свои виджеты** — обычная веб-страница. Редактор с подсветкой кода, шаблонами и живым предпросмотром.
- **Настройки виджетов**: шрифт, цвет, размер, разрядка букв и любые параметры, которые объявит сам виджет — форма строится автоматически.
- **Выравнивание**: при перетаскивании виджет прилипает к краям и центрам других виджетов и к краям экрана, розовые направляющие показывают привязку.
- **Слои**: «на столе» (под окнами), «как окно», «поверх всех». Прозрачность и масштаб для каждого виджета.
- **❄️ Зимний режим**: снегопад, сугробы на окнах и Доке / панели задач, сосульки и новогодняя гирлянда.

## Установка

Скачайте файл для своей системы со страницы **[Releases](https://github.com/salievyt/DeskWidgets/releases/latest)**.

### Windows 10 / 11

- `DeskWidgets-Setup-x.y.z.exe` — установщик, или
- `DeskWidgets-Portable-x.y.z.exe` — запускается без установки.

Приложение не подписано сертификатом: в окне SmartScreen нажмите **«Подробнее» → «Выполнить в любом случае»**.

### Linux

```bash
# AppImage — работает в любом дистрибутиве
chmod +x DeskWidgets-*.AppImage && ./DeskWidgets-*.AppImage

# Debian / Ubuntu
sudo apt install ./deskwidgets_*_amd64.deb
```

Для слоя «на столе» и сугробов на окнах нужен X11 и `wmctrl` (`sudo apt install wmctrl x11-utils`; deb-пакет ставит их сам). На Wayland виджеты работают как обычные окна.

### macOS 14+

1. Скачайте `DeskWidgets-macOS.zip`, распакуйте и перенесите **DeskWidgets.app** в «Программы».
2. Первый запуск: правый клик → **«Открыть»** (приложение подписано локально, без Apple Developer ID).
   Если macOS всё равно не пускает: `xattr -cr /Applications/DeskWidgets.app`.

## Как пользоваться

| Действие | macOS | Windows / Linux |
|---|---|---|
| Добавить виджет | Галерея → «Добавить» | Галерея → «Добавить» |
| Переместить | ⌘ + перетаскивание | Ctrl + перетаскивание |
| Режим перемещения | меню-бар → «Режим перемещения» | трей / боковая панель → «Перемещение» |
| Двигать без привязки | ⌥ при перетаскивании | Alt при перетаскивании |
| Настроить, закрепить, слой | правый клик по виджету | правый клик по виджету |

## Свой виджет

Виджет — это папка с `index.html` и `widget.json`:

```json
{
  "name": "Мой виджет",
  "icon": "✨",
  "width": 280,
  "height": 180,
  "background": "glass",
  "cornerRadius": 22,
  "settings": [
    { "key": "color", "type": "color", "label": "Цвет", "default": "#ffffff" },
    { "key": "size", "type": "range", "label": "Размер", "default": 40, "min": 12, "max": 96 }
  ]
}
```

В странице доступен объект `desk`:

```js
await desk.system()                 // cpu, memory, disk, battery, uptime, host, os
desk.settings                       // текущие настройки экземпляра
desk.onSettings(s => apply(s))      // изменения настроек
await desk.storage.get(key, def)    // сохранённые данные экземпляра
await desk.storage.set(key, value)
desk.open(url)                      // открыть ссылку в браузере
```

Типы параметров в `settings`: `select`, `range`, `color`, `toggle`, `text`, `number`.

## Сборка из исходников

```bash
# macOS (Swift / SwiftUI)
./build.sh                       # → build/DeskWidgets.app

# Windows / Linux (Electron)
cd cross-platform
npm install
npm start                        # запуск для разработки
npm run dist:win                 # → dist/*.exe
npm run dist:linux               # → dist/*.AppImage, *.deb, *.tar.gz
```

Новый релиз собирается автоматически GitHub Actions при пуше тега:

```bash
git tag v1.0.1 && git push origin v1.0.1
```

## Структура

```
Sources/DeskWidgets/     нативное приложение для macOS (SwiftUI + WKWebView)
cross-platform/          версия для Windows и Linux (Electron)
  src/main/              окна виджетов, привязка, зимний режим, системные метрики
  src/preload/           API desk для виджетов
  src/renderer/          интерфейс приложения и оверлеи
  src/widgets/           встроенные виджеты (HTML + widget.json)
.github/workflows/       автоматическая сборка релизов
```

## Лицензия

MIT
