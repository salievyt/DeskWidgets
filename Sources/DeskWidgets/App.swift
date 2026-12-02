import SwiftUI
import AppKit

@main
struct DeskWidgetsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = WidgetStore.shared

    var body: some Scene {
        Window("DeskWidgets", id: "main") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 1000, minHeight: 660)
        }
        .defaultSize(width: 1180, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Новый виджет") {
                    store.editor.newWidget()
                    store.route = .editor
                }
                .keyboardShortcut("n")
                Button("Импорт виджета…") { store.importHTML() }
                    .keyboardShortcut("o")
            }
            CommandMenu("Виджеты") {
                Toggle("Режим перемещения", isOn: $store.layoutMode).keyboardShortcut("l", modifiers: [.command, .shift])
                Toggle("Привязка к другим виджетам", isOn: $store.snapping)
                Toggle("Скрыть все виджеты", isOn: $store.hidden).keyboardShortcut("h", modifiers: [.command, .shift])
            }
        }

        MenuBarExtra {
            MenuBarContent().environmentObject(store)
        } label: {
            Image(systemName: "square.grid.2x2.fill")
        }

        Settings {
            SettingsView().environmentObject(store)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { WidgetStore.shared.bootstrap() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct MenuBarContent: View {
    @EnvironmentObject var store: WidgetStore
    @ObservedObject var winter = WinterController.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Открыть DeskWidgets") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Toggle("Режим перемещения", isOn: $store.layoutMode)
        Toggle("Привязка к другим виджетам", isOn: $store.snapping)
        Toggle("Скрыть виджеты", isOn: $store.hidden)
        Divider()
        Toggle("❄️ Зимний режим", isOn: $winter.enabled)
        if winter.enabled {
            Button("Стряхнуть снег") { winter.shakeOff() }
        }
        Divider()
        Menu("Добавить виджет") {
            ForEach(store.builtIns) { def in
                Button(def.manifest.name) { store.add(def) }
            }
            if !store.custom.isEmpty {
                Divider()
                ForEach(store.custom) { def in
                    Button(def.manifest.name) { store.add(def) }
                }
            }
        }
        Button("Новый виджет…") {
            store.editor.newWidget()
            store.route = .editor
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Выйти") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: WidgetStore

    var body: some View {
        Form {
            Toggle("Запускать при входе в систему", isOn: Binding(
                get: { store.launchAtLogin }, set: { store.launchAtLogin = $0 }))
            LabeledContent("Папка виджетов") {
                Button("Открыть") { store.openWidgetsFolder() }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
    }
}

struct ContentView: View {
    @EnvironmentObject var store: WidgetStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { store.route }, set: { if let r = $0 { store.route = r } })) {
                Section("Виджеты") {
                    Label("Галерея", systemImage: "square.grid.2x2").tag(Route.gallery)
                    Label("На рабочем столе", systemImage: "macwindow.on.rectangle")
                        .badge(store.instances.count)
                        .tag(Route.desktop)
                    Label("Мои виджеты", systemImage: "person.crop.square")
                        .badge(store.custom.count)
                        .tag(Route.mine)
                }
                Section("Эффекты") {
                    Label("Зима", systemImage: "snowflake")
                        .badge(WinterController.shared.enabled ? "вкл" : nil)
                        .tag(Route.winter)
                }
                Section("Разработка") {
                    Label("Редактор", systemImage: "chevron.left.forwardslash.chevron.right").tag(Route.editor)
                    Label("Документация", systemImage: "book").tag(Route.docs)
                }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
            .safeAreaInset(edge: .bottom) { sidebarFooter }
        } detail: {
            Group {
                switch store.route {
                case .gallery: GalleryView()
                case .desktop: DesktopView()
                case .mine: MyWidgetsView()
                case .editor: EditorView(editor: store.editor)
                case .docs: DocsView()
                case .winter: WinterView()
                }
            }
            .overlay(alignment: .bottom) {
                if let t = store.toast {
                    Toast(text: t)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openMainWindow)) { _ in
            openWindow(id: "main")
        }
    }

    private var sidebarFooter: some View {
        VStack(spacing: 8) {
            Toggle(isOn: $store.layoutMode) {
                Label("Перемещение", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
            }
            Toggle(isOn: $store.snapping) {
                Label("Привязка", systemImage: "rectangle.split.3x1")
            }
            Toggle(isOn: $store.hidden) {
                Label("Скрыть виджеты", systemImage: "eye.slash")
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.callout)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(10)
    }
}
