import SwiftUI

struct DocsView: View {
    @EnvironmentObject var store: WidgetStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageHeader(title: "Как писать виджеты",
                           subtitle: "Виджет — это обычная веб-страница, которая живёт на рабочем столе.")

                section("1. Структура", icon: "folder") {
                    Text("Каждый виджет — это папка с файлом **index.html** и описанием **widget.json**. Рядом можно класть картинки, шрифты, CSS и JS — подключайте их относительными путями.")
                    code("""
                    ~/Library/Application Support/DeskWidgets/widgets/
                      └── my-widget/
                          ├── index.html
                          ├── widget.json
                          └── logo.png
                    """)
                    Button { store.openWidgetsFolder() } label: { Label("Открыть папку виджетов", systemImage: "folder") }
                }

                section("2. widget.json", icon: "curlybraces") {
                    Text("Все поля необязательные — редактор заполняет их сам.")
                    code("""
                    {
                      "name": "Мой виджет",
                      "summary": "Короткое описание",
                      "icon": "sparkles",        // имя SF Symbol
                      "width": 280,
                      "height": 180,
                      "background": "glass",     // "glass" — размытое стекло, "none" — прозрачный
                      "cornerRadius": 22
                    }
                    """)
                }

                section("3. JavaScript API", icon: "function") {
                    Text("В каждом виджете доступен глобальный объект **desk**. Все методы возвращают Promise.")
                    apiRow("await desk.system()",
                           "Состояние Mac: cpu (%), memory {used, total, percent}, disk {used, total, free, percent}, battery {percent, charging, pluggedIn} или null, uptime (сек), host, os, cores.")
                    apiRow("await desk.storage.get(key, fallback)",
                           "Прочитать значение, сохранённое этим экземпляром виджета. Любой JSON.")
                    apiRow("await desk.storage.set(key, value)",
                           "Сохранить значение — переживёт перезапуск приложения.")
                    apiRow("desk.open(url)", "Открыть ссылку в браузере по умолчанию. Обычные ссылки <a href> тоже открываются в браузере.")
                    apiRow("desk.instanceId", "Уникальный ID экземпляра на рабочем столе.")
                    code("""
                    <div id="cpu"></div>
                    <script>
                      setInterval(async () => {
                        const s = await desk.system();
                        cpu.textContent = Math.round(s.cpu) + '%';
                      }, 2000);
                    </script>
                    """)
                }

                section("4. Советы", icon: "lightbulb") {
                    tip("arrow.up.and.down.and.arrow.left.and.right", "Перемещение: зажмите ⌘ и тяните виджет, или включите «Режим перемещения» в меню-баре.")
                    tip("rectangle.split.3x1", "Выравнивание: при перетаскивании виджет прилипает к краям, центрам и отступам других виджетов и к краям экрана — розовые линии показывают привязку. Зажмите ⌥, чтобы двигать свободно.")
                    tip("cursorarrow.click.2", "Правый клик по виджету — меню: закрепить, слой, редактировать, убрать, веб-инспектор.")
                    tip("paintbrush", "Фон страницы по умолчанию прозрачный. Для стеклянного виджета используйте белый текст.")
                    tip("network", "fetch() работает с любыми API, которые разрешают CORS (например, open-meteo.com).")
                    tip("square.3.layers.3d", "Слои: «На столе» — под окнами, «Как окно» — обычное окно, «Поверх всех» — всегда сверху.")
                    tip("ant", "Отладка: правый клик → Inspect Element открывает Safari Web Inspector.")
                }
            }
            .padding(28)
            .frame(maxWidth: 860, alignment: .leading)
        }
        .navigationTitle("Документация")
    }

    private func section<C: View>(_ title: String, icon: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.title3.weight(.semibold))
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.07)))
    }

    private func code(_ s: String) -> some View {
        Text(s)
            .font(.system(.callout, design: .monospaced))
            .textSelection(.enabled)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.11, green: 0.11, blue: 0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .foregroundStyle(Color(white: 0.88))
    }

    private func apiRow(_ sig: String, _ desc: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(sig).font(.system(.callout, design: .monospaced).weight(.semibold)).foregroundStyle(.tint)
            Text(desc).foregroundStyle(.secondary)
        }
        .textSelection(.enabled)
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(.tint).frame(width: 22)
            Text(text)
        }
    }
}
