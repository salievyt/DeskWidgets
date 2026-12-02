import AppKit
import WebKit

final class WidgetPanel: NSPanel {
    weak var controller: DesktopWidgetController?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// NSMenuItem that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, symbol: String? = nil, state: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        self.state = state ? .on : .off
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { handler() }
}

/// Dashed overlay shown in "layout mode": lets the user drag the widget anywhere.
final class LayoutOverlayView: NSView {
    var title = ""
    var radius: CGFloat = 22

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard let c = (window as? WidgetPanel)?.controller else { return }
        c.onDragRequest?(c, event)
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 1.5, dy: 1.5)
        let path = NSBezierPath(roundedRect: r, xRadius: max(0, radius - 1.5), yRadius: max(0, radius - 1.5))
        NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
        path.fill()
        NSColor.controlAccentColor.setStroke()
        path.lineWidth = 2
        path.setLineDash([7, 5], count: 2, phase: 0)
        path.stroke()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let text = "✥  \(title)" as NSString
        let size = text.size(withAttributes: attrs)
        let pill = NSRect(x: bounds.midX - size.width / 2 - 10, y: bounds.midY - size.height / 2 - 5,
                          width: size.width + 20, height: size.height + 10)
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        text.draw(at: NSPoint(x: pill.minX + 10, y: pill.minY + 5), withAttributes: attrs)
    }
}

@MainActor
final class DesktopWidgetController: NSObject, NSWindowDelegate {
    private(set) var instance: WidgetInstance
    private(set) var definition: WidgetDefinition
    let panel: WidgetPanel
    let webView: WidgetWebView
    private let container = NSView()
    private let overlay = LayoutOverlayView()
    private var effect: NSVisualEffectView?
    private var applying = false
    private var layoutMode = false
    var isDragging = false
    var onDragRequest: ((DesktopWidgetController, NSEvent) -> Void)?

    var onMove: ((UUID, CGPoint) -> Void)?
    var onAction: ((DesktopWidgetController, MenuAction) -> Void)?

    enum MenuAction { case toggleLock, setLevel(WidgetLevel), remove, edit, reload, configure }

    init(instance: WidgetInstance, definition: WidgetDefinition) {
        self.instance = instance
        self.definition = definition
        panel = WidgetPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        webView = WidgetWeb.make(scope: instance.id.uuidString,
                                 settings: Self.effective(instance, definition))
        super.init()

        panel.controller = self
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.delegate = self
        webView.controller = self

        container.wantsLayer = true
        panel.contentView = container
        buildViews()
        apply(instance)
        reload()
        panel.orderFrontRegardless()
    }

    private func buildViews() {
        container.subviews.forEach { $0.removeFromSuperview() }
        let radius = CGFloat(definition.manifest.cornerRadius)
        container.layer?.cornerRadius = radius
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true

        if definition.manifest.background == .glass {
            let e = NSVisualEffectView()
            e.material = .hudWindow
            e.blendingMode = .behindWindow
            e.state = .active
            e.appearance = NSAppearance(named: .darkAqua)
            e.maskImage = Self.maskImage(radius: radius)
            e.autoresizingMask = [.width, .height]
            container.addSubview(e)
            effect = e
            container.layer?.borderWidth = 0.5
            container.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
            panel.hasShadow = true
        } else {
            effect = nil
            container.layer?.borderWidth = 0
            panel.hasShadow = false
        }

        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)

        overlay.autoresizingMask = [.width, .height]
        overlay.title = definition.manifest.name
        overlay.radius = radius
        container.addSubview(overlay)
        layoutSubviews()
    }

    private func layoutSubviews() {
        let b = container.bounds
        effect?.frame = b
        webView.frame = b
        overlay.frame = b
        overlay.isHidden = !(layoutMode && !instance.locked)
        overlay.needsDisplay = true
    }

    private static func maskImage(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let img = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        img.resizingMode = .stretch
        return img
    }

    func apply(_ inst: WidgetInstance) {
        applying = true
        defer { applying = false }
        instance = inst
        let size = NSSize(width: definition.manifest.width * inst.scale,
                          height: definition.manifest.height * inst.scale)
        var frame = NSRect(origin: NSPoint(x: inst.x, y: inst.y), size: size)
        if !NSScreen.screens.contains(where: { $0.frame.intersects(frame) }),
           let screen = NSScreen.main?.visibleFrame {
            frame.origin = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2)
        }
        panel.setFrame(frame, display: true)
        panel.level = Self.windowLevel(inst.level)
        panel.alphaValue = inst.opacity
        webView.pageZoom = inst.scale
        layoutSubviews()
    }

    static func effective(_ inst: WidgetInstance, _ def: WidgetDefinition) -> [String: JSONValue] {
        def.manifest.defaultSettings.merging(inst.settings ?? [:]) { _, new in new }
    }

    func pushSettings(_ inst: WidgetInstance) {
        instance = inst
        WidgetWeb.push(webView, settings: Self.effective(inst, definition))
    }

    static func windowLevel(_ level: WidgetLevel) -> NSWindow.Level {
        switch level {
        case .desktop: return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        case .normal: return .normal
        case .floating: return .floating
        }
    }

    func update(definition def: WidgetDefinition) {
        definition = def
        buildViews()
        apply(instance)
        reload()
    }

    func reload() {
        WidgetWeb.load(webView, html: definition.html, folder: definition.folder)
    }

    func setLayoutMode(_ on: Bool) {
        layoutMode = on
        layoutSubviews()
    }

    func setHidden(_ hidden: Bool) {
        hidden ? panel.orderOut(nil) : panel.orderFrontRegardless()
    }

    func close() {
        WidgetWeb.teardown(webView)
        panel.orderOut(nil)
        panel.close()
    }

    func finishDrag() {
        instance.x = panel.frame.origin.x
        instance.y = panel.frame.origin.y
        onMove?(instance.id, panel.frame.origin)
    }

    func windowDidMove(_ notification: Notification) {
        guard !applying, !isDragging else { return }
        instance.x = panel.frame.origin.x
        instance.y = panel.frame.origin.y
        onMove?(instance.id, panel.frame.origin)
    }

    func populate(_ menu: NSMenu) {
        let header = NSMenuItem(title: definition.manifest.name, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Перезагрузить", symbol: "arrow.clockwise") { [weak self] in
            guard let self else { return }; self.onAction?(self, .reload)
        })
        menu.addItem(ActionMenuItem(instance.locked ? "Открепить" : "Закрепить на месте",
                                    symbol: instance.locked ? "lock.open" : "lock") { [weak self] in
            guard let self else { return }; self.onAction?(self, .toggleLock)
        })
        let levelItem = NSMenuItem(title: "Расположение", action: nil, keyEquivalent: "")
        levelItem.image = NSImage(systemSymbolName: "square.3.layers.3d", accessibilityDescription: nil)
        let sub = NSMenu()
        for lvl in WidgetLevel.allCases {
            sub.addItem(ActionMenuItem(lvl.title, state: instance.level == lvl) { [weak self] in
                guard let self else { return }; self.onAction?(self, .setLevel(lvl))
            })
        }
        levelItem.submenu = sub
        menu.addItem(levelItem)
        if !definition.manifest.settings.isEmpty {
            menu.addItem(ActionMenuItem("Настроить…", symbol: "slider.horizontal.3") { [weak self] in
                guard let self else { return }; self.onAction?(self, .configure)
            })
        }
        menu.addItem(ActionMenuItem(definition.isBuiltIn ? "Открыть копию в редакторе" : "Редактировать",
                                    symbol: "chevron.left.forwardslash.chevron.right") { [weak self] in
            guard let self else { return }; self.onAction?(self, .edit)
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Убрать с рабочего стола", symbol: "trash") { [weak self] in
            guard let self else { return }; self.onAction?(self, .remove)
        })
    }
}
