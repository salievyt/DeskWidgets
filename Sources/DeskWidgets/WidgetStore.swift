import AppKit
import SwiftUI
import ServiceManagement

enum Route: Hashable {
    case gallery, desktop, mine, editor, docs, winter
}

@MainActor
final class WidgetStore: ObservableObject {
    static let shared = WidgetStore()

    let builtIns: [WidgetDefinition] = BuiltInWidgets.all
    @Published private(set) var custom: [WidgetDefinition] = []
    @Published private(set) var instances: [WidgetInstance] = []
    @Published var route: Route = .gallery
    @Published var layoutMode = false {
        didSet { controllers.values.forEach { $0.setLayoutMode(layoutMode) } }
    }
    @Published var hidden = false {
        didSet { controllers.values.forEach { $0.setHidden(hidden) } }
    }
    @Published var toast: String?
    @Published var configuring: Set<UUID> = []
    @Published var snapping: Bool = UserDefaults.standard.object(forKey: "snapping") as? Bool ?? true {
        didSet { UserDefaults.standard.set(snapping, forKey: "snapping") }
    }

    let editor = EditorModel()
    private var controllers: [UUID: DesktopWidgetController] = [:]
    private var bootstrapped = false
    private var eventMonitor: Any?

    let supportDir: URL
    let widgetsDir: URL
    private let instancesURL: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        supportDir = base.appendingPathComponent("DeskWidgets", isDirectory: true)
        widgetsDir = supportDir.appendingPathComponent("widgets", isDirectory: true)
        instancesURL = supportDir.appendingPathComponent("instances.json")
        try? FileManager.default.createDirectory(at: widgetsDir, withIntermediateDirectories: true)
    }

    var all: [WidgetDefinition] { builtIns + custom }

    func definition(for id: String) -> WidgetDefinition? { all.first { $0.id == id } }

    func count(of def: WidgetDefinition) -> Int { instances.filter { $0.widgetId == def.id }.count }

    // MARK: Lifecycle

    func bootstrap() {
        guard !bootstrapped else { return }
        bootstrapped = true
        loadCustom()
        loadInstances()
        instances.forEach(spawn)
        WinterController.shared.start()

        // ⌘ + drag moves any unlocked widget, without entering layout mode.
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            if event.modifierFlags.contains(.command),
               let panel = event.window as? WidgetPanel,
               let c = panel.controller, !c.instance.locked {
                WidgetStore.shared.beginDrag(c, event: event)
                return nil
            }
            return event
        }
    }

    private func spawn(_ inst: WidgetInstance) {
        guard let def = definition(for: inst.widgetId) else { return }
        let c = DesktopWidgetController(instance: inst, definition: def)
        c.setLayoutMode(layoutMode)
        if hidden { c.setHidden(true) }
        c.onMove = { [weak self] id, origin in
            guard let self, let i = self.instances.firstIndex(where: { $0.id == id }) else { return }
            self.instances[i].x = origin.x
            self.instances[i].y = origin.y
            self.saveInstances()
        }
        c.onAction = { [weak self] ctrl, action in self?.handle(action, from: ctrl) }
        c.onDragRequest = { [weak self] ctrl, event in self?.beginDrag(ctrl, event: event) }
        controllers[inst.id] = c
    }

    private func handle(_ action: DesktopWidgetController.MenuAction, from c: DesktopWidgetController) {
        var inst = c.instance
        switch action {
        case .reload: c.reload()
        case .toggleLock: inst.locked.toggle(); update(inst)
        case .setLevel(let l): inst.level = l; update(inst)
        case .remove: remove(inst.id)
        case .configure:
            configuring.insert(inst.id)
            route = .desktop
            showMainWindow()
        case .edit:
            editor.load(c.definition, asCopy: c.definition.isBuiltIn)
            route = .editor
            showMainWindow()
        }
    }

    func beginDrag(_ c: DesktopWidgetController, event: NSEvent) {
        let others = controllers.values
            .filter { $0 !== c && $0.panel.isVisible }
            .map { $0.panel.frame }
        WidgetDragger.drag(c, event: event, others: others, enabled: snapping)
    }

    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }) {
            w.makeKeyAndOrderFront(nil)
        } else {
            NotificationCenter.default.post(name: .openMainWindow, object: nil)
        }
    }

    // MARK: Instances

    func add(_ def: WidgetDefinition) {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let inst = WidgetInstance(
            widgetId: def.id,
            x: screen.midX - def.manifest.width / 2 + .random(in: -180...180),
            y: screen.midY - def.manifest.height / 2 + .random(in: -140...140))
        instances.append(inst)
        spawn(inst)
        saveInstances()
        if hidden { hidden = false }
        flash("«\(def.manifest.name)» добавлен на рабочий стол")
    }

    func update(_ inst: WidgetInstance) {
        guard let i = instances.firstIndex(where: { $0.id == inst.id }) else { return }
        instances[i] = inst
        controllers[inst.id]?.apply(inst)
        saveInstances()
    }

    func setSetting(_ id: UUID, key: String, value: JSONValue) {
        guard let i = instances.firstIndex(where: { $0.id == id }) else { return }
        var s = instances[i].settings ?? [:]
        s[key] = value
        instances[i].settings = s
        controllers[id]?.pushSettings(instances[i])
        saveInstances()
    }

    func remove(_ id: UUID) {
        controllers[id]?.close()
        controllers[id] = nil
        instances.removeAll { $0.id == id }
        WidgetStorage.clear(id.uuidString)
        saveInstances()
    }

    func reload(_ id: UUID) { controllers[id]?.reload() }

    func reveal(_ id: UUID) {
        guard let c = controllers[id] else { return }
        if hidden { hidden = false }
        c.panel.orderFrontRegardless()
        let layer = c.panel.contentView?.layer
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 0.2; anim.toValue = 1; anim.duration = 0.25; anim.repeatCount = 3
        layer?.add(anim, forKey: "blink")
    }

    func removeAll() {
        instances.map(\.id).forEach(remove)
    }

    private func loadInstances() {
        guard let data = try? Data(contentsOf: instancesURL),
              let list = try? JSONDecoder().decode([WidgetInstance].self, from: data) else { return }
        instances = list.filter { definition(for: $0.widgetId) != nil }
    }

    private func saveInstances() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? enc.encode(instances).write(to: instancesURL, options: .atomic)
    }

    // MARK: Custom widgets

    func loadCustom() {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: widgetsDir, includingPropertiesForKeys: nil)) ?? []
        var result: [WidgetDefinition] = []
        for dir in dirs where dir.hasDirectoryPath {
            let index = dir.appendingPathComponent("index.html")
            guard let html = try? String(contentsOf: index, encoding: .utf8) else { continue }
            var manifest: WidgetManifest
            if let data = try? Data(contentsOf: dir.appendingPathComponent("widget.json")),
               let m = try? JSONDecoder().decode(WidgetManifest.self, from: data) {
                manifest = m
            } else {
                manifest = WidgetManifest(id: "", name: dir.lastPathComponent, summary: "",
                                          icon: "sparkles", category: "Мои", width: 280, height: 180)
            }
            manifest.id = "user." + dir.lastPathComponent
            result.append(WidgetDefinition(manifest: manifest, html: html, isBuiltIn: false, folder: dir))
        }
        custom = result.sorted { $0.manifest.name.localizedCompare($1.manifest.name) == .orderedAscending }
    }

    private func folderName(for id: String) -> String {
        id.hasPrefix("user.") ? String(id.dropFirst(5)) : id
    }

    @discardableResult
    func saveCustom(manifest m: WidgetManifest, html: String) -> WidgetDefinition? {
        var manifest = m
        let folder = folderName(for: manifest.id)
        let dir = widgetsDir.appendingPathComponent(folder, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            manifest.id = "user." + folder
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            var onDisk = manifest
            onDisk.id = folder
            try enc.encode(onDisk).write(to: dir.appendingPathComponent("widget.json"), options: .atomic)
            try html.write(to: dir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        } catch {
            flash("Не удалось сохранить: \(error.localizedDescription)")
            return nil
        }
        loadCustom()
        guard let def = definition(for: manifest.id) else { return nil }
        for (id, c) in controllers where c.definition.id == def.id {
            _ = id
            c.update(definition: def)
        }
        return def
    }

    func deleteCustom(_ def: WidgetDefinition) {
        guard !def.isBuiltIn, let folder = def.folder else { return }
        instances.filter { $0.widgetId == def.id }.map(\.id).forEach(remove)
        try? FileManager.default.trashItem(at: folder, resultingItemURL: nil)
        loadCustom()
        if editor.editingId == def.id { editor.editingId = nil }
        flash("Виджет перемещён в Корзину")
    }

    func importHTML() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.html, .folder]
        panel.canChooseDirectories = true
        panel.message = "Выберите .html файл или папку виджета (с index.html)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let fm = FileManager.default
        let slug = Self.newSlug(from: url.deletingPathExtension().lastPathComponent)
        let dest = widgetsDir.appendingPathComponent(slug, isDirectory: true)
        do {
            if url.hasDirectoryPath {
                guard fm.fileExists(atPath: url.appendingPathComponent("index.html").path) else {
                    flash("В папке нет index.html"); return
                }
                try fm.copyItem(at: url, to: dest)
            } else {
                try fm.createDirectory(at: dest, withIntermediateDirectories: true)
                try fm.copyItem(at: url, to: dest.appendingPathComponent("index.html"))
            }
        } catch {
            flash("Ошибка импорта: \(error.localizedDescription)"); return
        }
        loadCustom()
        route = .mine
        flash("Виджет импортирован")
    }

    func openWidgetsFolder() { NSWorkspace.shared.open(widgetsDir) }

    static func newSlug(from name: String) -> String {
        let latin = name.applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? name
        let cleaned = latin.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let base = String(cleaned).split(separator: "-").joined(separator: "-").prefix(24)
        let suffix = UUID().uuidString.prefix(4).lowercased()
        return (base.isEmpty ? "widget" : String(base)) + "-" + suffix
    }

    // MARK: Editor

    func saveFromEditor(addToDesktop: Bool) {
        let id = editor.editingId ?? "user." + Self.newSlug(from: editor.name)
        let m = editor.manifest(id: id)
        guard let def = saveCustom(manifest: m, html: editor.html) else { return }
        editor.editingId = def.id
        editor.savedHTML = editor.html
        if addToDesktop { add(def) } else { flash("Сохранено") }
    }

    // MARK: Misc

    func flash(_ text: String) {
        withAnimation(.spring(duration: 0.35)) { toast = text }
        let current = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard self?.toast == current else { return }
            withAnimation(.easeOut(duration: 0.3)) { self?.toast = nil }
        }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                flash("Автозапуск: \(error.localizedDescription)")
            }
            objectWillChange.send()
        }
    }
}

extension Notification.Name {
    static let openMainWindow = Notification.Name("DeskWidgets.openMainWindow")
}

@MainActor
final class EditorModel: ObservableObject {
    @Published var editingId: String?
    @Published var name = "Мой виджет"
    @Published var summary = ""
    @Published var icon = "sparkles"
    @Published var width: Double = 280
    @Published var height: Double = 180
    @Published var background: WidgetBackground = .glass
    @Published var cornerRadius: Double = 22
    @Published var html = Templates.starter.html
    @Published var previewHTML = Templates.starter.html
    @Published var previewNonce = 0
    @Published var savedHTML: String? = nil

    var folder: URL? {
        guard let id = editingId else { return nil }
        return WidgetStore.shared.definition(for: id)?.folder
    }

    func manifest(id: String) -> WidgetManifest {
        WidgetManifest(id: id, name: name.isEmpty ? "Без названия" : name, summary: summary, icon: icon,
                       category: "Мои", width: width, height: height, background: background,
                       cornerRadius: cornerRadius)
    }

    func newWidget(_ t: Templates.Template = Templates.starter) {
        editingId = nil
        name = t.name
        summary = ""
        icon = t.icon
        width = t.width
        height = t.height
        background = .glass
        cornerRadius = 22
        html = t.html
        previewHTML = t.html
        savedHTML = nil
        previewNonce += 1
    }

    func applyTemplate(_ t: Templates.Template) {
        html = t.html
        width = t.width
        height = t.height
        previewHTML = t.html
        previewNonce += 1
    }

    func load(_ def: WidgetDefinition, asCopy: Bool) {
        let m = def.manifest
        editingId = asCopy ? nil : def.id
        name = asCopy ? m.name + " (копия)" : m.name
        summary = m.summary
        icon = m.icon
        width = m.width
        height = m.height
        background = m.background
        cornerRadius = m.cornerRadius
        html = def.html
        previewHTML = def.html
        savedHTML = asCopy ? nil : def.html
        previewNonce += 1
    }
}
