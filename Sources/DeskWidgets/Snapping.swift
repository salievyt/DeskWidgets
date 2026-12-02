import AppKit
import QuartzCore

/// Custom widget dragging with snapping to other widgets and screen edges, with Figma-style guides.
@MainActor
enum WidgetDragger {
    static let threshold: CGFloat = 8
    static let gap: CGFloat = 12
    static let screenMargin: CGFloat = 16

    private struct Snap {
        var delta: CGFloat
        var guide: (CGFloat, CGFloat, CGFloat)? // position, from, to
    }

    static func drag(_ controller: DesktopWidgetController, event: NSEvent, others: [NSRect], enabled: Bool) {
        let panel = controller.panel
        let startMouse = NSEvent.mouseLocation
        let startOrigin = panel.frame.origin
        var guides: GuideOverlay?
        controller.isDragging = true
        NSCursor.closedHand.push()
        defer {
            NSCursor.pop()
            guides?.close()
            controller.isDragging = false
            controller.finishDrag()
        }

        while let e = NSApp.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .flagsChanged],
                                      until: .distantFuture, inMode: .eventTracking, dequeue: true) {
            if e.type == .leftMouseUp { break }
            let m = NSEvent.mouseLocation
            var frame = panel.frame
            frame.origin = CGPoint(x: startOrigin.x + m.x - startMouse.x, y: startOrigin.y + m.y - startMouse.y)

            var lines: [(vertical: Bool, pos: CGFloat, from: CGFloat, to: CGFloat)] = []
            // ⌥ временно отключает привязку.
            if enabled && !e.modifierFlags.contains(.option) {
                let screen = NSScreen.screens.first { $0.frame.contains(m) } ?? NSScreen.main
                let vis = screen?.visibleFrame ?? .zero
                if let sx = bestSnap(frame: frame, others: others, vis: vis, vertical: true) {
                    frame.origin.x += sx.delta
                    if let g = sx.guide { lines.append((true, g.0, g.1, g.2)) }
                }
                if let sy = bestSnap(frame: frame, others: others, vis: vis, vertical: false) {
                    frame.origin.y += sy.delta
                    if let g = sy.guide { lines.append((false, g.0, g.1, g.2)) }
                }
                // Recompute guide extents with the final frame.
                lines = lines.map { l in
                    l.vertical
                        ? (true, l.pos, min(l.from, frame.minY), max(l.to, frame.maxY))
                        : (false, l.pos, min(l.from, frame.minX), max(l.to, frame.maxX))
                }
            }
            panel.setFrameOrigin(frame.origin)

            if let screen = NSScreen.screens.first(where: { $0.frame.contains(m) }) ?? NSScreen.main {
                if guides?.screen != screen { guides?.close(); guides = GuideOverlay(screen: screen) }
                guides?.show(lines, widget: frame)
            }
        }
    }

    /// Finds the smallest snapping correction along one axis.
    private static func bestSnap(frame f: NSRect, others: [NSRect], vis: NSRect, vertical: Bool) -> Snap? {
        // For vertical guides we move along X.
        let mine: [CGFloat] = vertical ? [f.minX, f.midX, f.maxX] : [f.minY, f.midY, f.maxY]
        var best: Snap?

        func consider(_ target: CGFloat, _ mineValue: CGFloat, guideSpan: (CGFloat, CGFloat)?) {
            let d = target - mineValue
            guard abs(d) <= threshold, abs(d) < abs(best?.delta ?? .infinity) else { return }
            best = Snap(delta: d, guide: guideSpan.map { (target, $0.0, $0.1) })
        }

        for o in others {
            let theirs: [CGFloat] = vertical ? [o.minX, o.midX, o.maxX] : [o.minY, o.midY, o.maxY]
            let span = vertical ? (o.minY, o.maxY) : (o.minX, o.maxX)
            for t in theirs { for v in mine { consider(t, v, guideSpan: span) } }
            // Equal gap next to another widget.
            if vertical {
                consider(o.maxX + gap, f.minX, guideSpan: nil)
                consider(o.minX - gap, f.maxX, guideSpan: nil)
            } else {
                consider(o.maxY + gap, f.minY, guideSpan: nil)
                consider(o.minY - gap, f.maxY, guideSpan: nil)
            }
        }
        // Screen edges (with margin) and screen center.
        if vertical {
            consider(vis.minX + screenMargin, f.minX, guideSpan: nil)
            consider(vis.maxX - screenMargin, f.maxX, guideSpan: nil)
            consider(vis.midX, f.midX, guideSpan: (vis.minY, vis.maxY))
        } else {
            consider(vis.minY + screenMargin, f.minY, guideSpan: nil)
            consider(vis.maxY - screenMargin, f.maxY, guideSpan: nil)
            consider(vis.midY, f.midY, guideSpan: (vis.minX, vis.maxX))
        }
        return best
    }
}

/// Transparent click-through window that draws alignment guides.
@MainActor
final class GuideOverlay {
    let screen: NSScreen
    private let window: NSWindow
    private let lines = CAShapeLayer()
    private let dots = CAShapeLayer()
    private let outline = CAShapeLayer()

    init(screen: NSScreen) {
        self.screen = screen
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let host = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        host.wantsLayer = true
        window.contentView = host
        let pink = NSColor(red: 1, green: 0.18, blue: 0.47, alpha: 1).cgColor
        lines.strokeColor = pink
        lines.lineWidth = 1
        lines.fillColor = nil
        dots.fillColor = pink
        outline.strokeColor = NSColor.controlAccentColor.cgColor
        outline.fillColor = nil
        outline.lineWidth = 1
        outline.lineDashPattern = [4, 3]
        [outline, lines, dots].forEach { host.layer?.addSublayer($0) }
        window.orderFrontRegardless()
    }

    func show(_ items: [(vertical: Bool, pos: CGFloat, from: CGFloat, to: CGFloat)], widget: NSRect) {
        let o = screen.frame.origin
        let lp = CGMutablePath(), dp = CGMutablePath()
        for l in items {
            let a, b: CGPoint
            if l.vertical {
                a = CGPoint(x: l.pos - o.x, y: l.from - o.y)
                b = CGPoint(x: l.pos - o.x, y: l.to - o.y)
            } else {
                a = CGPoint(x: l.from - o.x, y: l.pos - o.y)
                b = CGPoint(x: l.to - o.x, y: l.pos - o.y)
            }
            lp.move(to: a); lp.addLine(to: b)
            for p in [a, b] { dp.addEllipse(in: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lines.path = lp
        dots.path = dp
        outline.path = CGPath(rect: widget.offsetBy(dx: -o.x, dy: -o.y).insetBy(dx: -0.5, dy: -0.5), transform: nil)
        CATransaction.commit()
    }

    func close() {
        window.orderOut(nil)
        window.close()
    }
}
