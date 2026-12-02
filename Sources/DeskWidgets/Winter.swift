import AppKit
import QuartzCore

// MARK: - Settings + engine

/// "Зимний режим": падающий снег, сугробы на окнах и Доке, сосульки и гирлянда.
@MainActor
final class WinterController: ObservableObject {
    static let shared = WinterController()

    @Published var enabled: Bool { didSet { save("enabled", enabled); refresh() } }
    @Published var snowfall: Bool { didSet { save("snowfall", snowfall); configureOverlays() } }
    @Published var intensity: Double { didSet { save("intensity", intensity); configureOverlays() } }
    @Published var wind: Double { didSet { save("wind", wind); configureOverlays() } }
    @Published var bigFlakes: Bool { didSet { save("bigFlakes", bigFlakes); configureOverlays() } }
    @Published var drifts: Bool { didSet { save("drifts", drifts); refresh() } }
    @Published var dock: Bool { didSet { save("dock", dock); refresh() } }
    @Published var icicles: Bool { didSet { save("icicles", icicles); refresh() } }
    @Published var garland: Bool { didSet { save("garland", garland); configureOverlays() } }
    @Published var growthSpeed: Double { didSet { save("growth", growthSpeed) } }

    private var overlays: [SnowOverlay] = []
    private var timer: Timer?
    private var piles: [Int: Pile] = [:]
    private var lastTick = Date()
    private var dockCache: (time: Date, rects: [Int: CGRect]) = (.distantPast, [:])

    private struct Pile {
        var rect: CGRect
        var height: CGFloat
        var seed: UInt32
        var maxHeight: CGFloat
    }

    private struct Target {
        var id: Int
        var rect: CGRect      // Cocoa global coordinates
        var occluder: Bool
        var isDock: Bool
    }

    private init() {
        let d = UserDefaults.standard
        func b(_ k: String, _ def: Bool) -> Bool { d.object(forKey: "winter.\(k)") as? Bool ?? def }
        func n(_ k: String, _ def: Double) -> Double { d.object(forKey: "winter.\(k)") as? Double ?? def }
        enabled = b("enabled", false)
        snowfall = b("snowfall", true)
        intensity = n("intensity", 0.5)
        wind = n("wind", 0.15)
        bigFlakes = b("bigFlakes", true)
        drifts = b("drifts", true)
        dock = b("dock", true)
        icicles = b("icicles", true)
        garland = b("garland", true)
        growthSpeed = n("growth", 1)

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let c = WinterController.shared
                if c.enabled { c.rebuildOverlays() }
            }
        }
    }

    private func save(_ k: String, _ v: Any) { UserDefaults.standard.set(v, forKey: "winter.\(k)") }

    func start() { refresh() }

    private func refresh() {
        guard enabled else { teardown(); return }
        if overlays.count != NSScreen.screens.count { rebuildOverlays() } else { configureOverlays() }
        let needsTimer = drifts || dock
        if needsTimer, timer == nil {
            lastTick = Date()
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                MainActor.assumeIsolated { WinterController.shared.tick() }
            }
        } else if !needsTimer {
            timer?.invalidate(); timer = nil
            piles.removeAll()
        }
        tick()
    }

    private func rebuildOverlays() {
        overlays.forEach { $0.close() }
        overlays = NSScreen.screens.map { SnowOverlay(screen: $0) }
        configureOverlays()
    }

    private func configureOverlays() {
        guard enabled else { return }
        for o in overlays {
            o.configureSnow(on: snowfall, intensity: intensity, wind: wind, bigFlakes: bigFlakes)
            o.setGarland(garland)
        }
    }

    private func teardown() {
        timer?.invalidate(); timer = nil
        overlays.forEach { $0.close() }
        overlays.removeAll()
        piles.removeAll()
    }

    /// Стряхнуть весь снег с окон и Дока.
    func shakeOff() {
        for p in piles.values where p.height > 2 { burst(rect: p.rect, height: p.height) }
        for k in piles.keys { piles[k]?.height = 0 }
        tick()
    }

    // MARK: Simulation

    private func tick() {
        guard enabled, !overlays.isEmpty else { return }
        let now = Date()
        let dt = CGFloat(min(0.5, now.timeIntervalSince(lastTick)))
        lastTick = now

        let targets = collectTargets()
        let rate = snowfall ? 0.35 * CGFloat(growthSpeed) * CGFloat(0.4 + intensity) : 0

        var seen = Set<Int>()
        // Per-overlay geometry to draw.
        let caps = overlays.map { _ in CGMutablePath() }
        let ice = overlays.map { _ in CGMutablePath() }

        for (i, t) in targets.enumerated() {
            seen.insert(t.id)
            var p = piles[t.id] ?? Pile(rect: t.rect, height: 2, seed: UInt32.random(in: 0...UInt32.max),
                                        maxHeight: t.isDock ? 16 : 13)
            let r = p.rect
            if abs(r.minX - t.rect.minX) > 1 || abs(r.maxY - t.rect.maxY) > 1 || abs(r.width - t.rect.width) > 1 {
                // Окно сдвинули — снег осыпается.
                if p.height > 3 { burst(rect: r, height: p.height) }
                p.height = 0
                p.rect = t.rect
            } else {
                p.height = min(p.maxHeight, p.height + rate * dt)
            }
            piles[t.id] = p

            let top = t.rect.maxY
            let inset: CGFloat = t.isDock ? 10 : 9
            var segs: [(CGFloat, CGFloat)] = [(t.rect.minX + inset, t.rect.maxX - inset)]
            for j in 0..<i where targets[j].occluder {
                let o = targets[j].rect
                if o.minY < top + p.height + 1 && o.maxY > top - 2 {
                    segs = Self.subtract(segs, o.minX, o.maxX)
                    if segs.isEmpty { break }
                }
            }
            guard !segs.isEmpty else { continue }

            for (k, overlay) in overlays.enumerated() {
                let f = overlay.screen.frame
                guard top >= f.minY, top <= f.maxY else { continue }
                // Не заходим на меню-бар.
                let limit = overlay.screen.visibleFrame.maxY
                let h = (min(p.height, limit - top) * 2).rounded(.down) / 2
                guard h > 0.8 else { continue }
                for (a, b) in segs {
                    let x0 = max(a, f.minX), x1 = min(b, f.maxX)
                    guard x1 - x0 > 6 else { continue }
                    Self.addCap(caps[k], icicles: icicles ? ice[k] : nil,
                                x0: x0 - f.minX, x1: x1 - f.minX, y: top - f.minY, h: h,
                                originX: t.rect.minX - f.minX, seed: p.seed, maxH: p.maxHeight)
                }
            }
        }
        piles = piles.filter { seen.contains($0.key) }
        for (k, o) in overlays.enumerated() { o.update(caps: caps[k], icicles: ice[k]) }
    }

    private func collectTargets() -> [Target] {
        var result: [Target] = []
        let h0 = NSScreen.screens.first?.frame.height ?? 0

        if dock {
            if Date().timeIntervalSince(dockCache.time) > 2 {
                var rects: [Int: CGRect] = [:]
                for (i, s) in NSScreen.screens.enumerated() { rects[i] = Self.dockRect(for: s) }
                dockCache = (Date(), rects)
            }
            for i in NSScreen.screens.indices {
                if let r = dockCache.rects[i] {
                    result.append(Target(id: -(i + 1), rect: r, occluder: false, isDock: true))
                }
            }
        }
        guard drifts else { return result }

        let myPid = Int(getpid())
        guard let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return result
        }
        for w in raw {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            let pid = w[kCGWindowOwnerPID as String] as? Int ?? 0
            let alpha = w[kCGWindowAlpha as String] as? Double ?? 1
            let owner = w[kCGWindowOwnerName as String] as? String ?? ""
            guard alpha > 0.05,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b) else { continue }
            let isWidget = pid == myPid && layer < 0
            let isNormal = layer == 0 && owner != "Window Server" && r.width >= 80 && r.height >= 60
            guard isNormal || isWidget else { continue }
            let id = w[kCGWindowNumber as String] as? Int ?? 0
            let cocoa = CGRect(x: r.minX, y: h0 - r.maxY, width: r.width, height: r.height)
            result.append(Target(id: id, rect: cocoa, occluder: isNormal, isDock: false))
        }
        return result
    }

    private func burst(rect: CGRect, height: CGFloat) {
        for o in overlays {
            let f = o.screen.frame
            guard rect.maxY >= f.minY, rect.maxY <= f.maxY else { continue }
            let x0 = max(rect.minX + 8, f.minX), x1 = min(rect.maxX - 8, f.maxX)
            guard x1 > x0 else { continue }
            o.burst(x0: x0 - f.minX, x1: x1 - f.minX, y: rect.maxY - f.minY, h: height)
        }
    }

    // MARK: Geometry helpers

    private static func subtract(_ segs: [(CGFloat, CGFloat)], _ a: CGFloat, _ b: CGFloat) -> [(CGFloat, CGFloat)] {
        var out: [(CGFloat, CGFloat)] = []
        for (s, e) in segs {
            if b <= s || a >= e { out.append((s, e)); continue }
            if a > s { out.append((s, a)) }
            if b < e { out.append((b, e)) }
        }
        return out
    }

    nonisolated static func rnd(_ seed: UInt32, _ k: Int) -> CGFloat {
        var x = seed &+ UInt32(truncatingIfNeeded: k) &* 0x9E37_79B1
        x ^= x >> 16; x = x &* 0x7FEB_352D
        x ^= x >> 15; x = x &* 0x846C_A68B
        x ^= x >> 16
        return CGFloat(x % 10_000) / 10_000
    }

    /// Bumpy snow cap resting on a horizontal edge, plus optional icicles hanging below.
    private static func addCap(_ path: CGMutablePath, icicles: CGMutablePath?, x0: CGFloat, x1: CGFloat,
                               y: CGFloat, h: CGFloat, originX: CGFloat, seed: UInt32, maxH: CGFloat) {
        let step: CGFloat = 11
        var xs: [CGFloat] = [x0]
        var g = (((x0 - originX) / step).rounded(.down) + 1) * step + originX
        while g < x1 - 2 { xs.append(g); g += step }
        xs.append(x1)

        let pts: [CGPoint] = xs.map { x in
            let k = Int(((x - originX) / step).rounded())
            let edge = min(x - x0, x1 - x)
            let taper = min(1, edge / 16).squareRoot()
            let bump = 0.68 + 0.32 * rnd(seed, k) + 0.12 * sin((x - originX) / 37 + CGFloat(seed % 7))
            return CGPoint(x: x, y: y - 1 + h * bump * taper)
        }
        path.move(to: CGPoint(x: x0, y: y - 1.5))
        path.addLine(to: pts[0])
        for k in 1..<pts.count {
            let mid = CGPoint(x: (pts[k - 1].x + pts[k].x) / 2, y: (pts[k - 1].y + pts[k].y) / 2)
            path.addQuadCurve(to: mid, control: pts[k - 1])
        }
        path.addLine(to: pts[pts.count - 1])
        path.addLine(to: CGPoint(x: x1, y: y - 1.5))
        path.closeSubpath()

        guard let icicles, h > 4 else { return }
        for x in xs.dropFirst().dropLast() where x - x0 > 14 && x1 - x > 14 {
            let k = Int(((x - originX) / step).rounded())
            guard rnd(seed &+ 77, k) > 0.72 else { continue }
            let len = (4 + 10 * rnd(seed &+ 13, k)) * min(1, h / maxH)
            let w = 1.6 + 1.4 * rnd(seed &+ 5, k)
            icicles.move(to: CGPoint(x: x - w, y: y - 0.5))
            icicles.addQuadCurve(to: CGPoint(x: x, y: y - len), control: CGPoint(x: x - w * 0.4, y: y - len * 0.5))
            icicles.addQuadCurve(to: CGPoint(x: x + w, y: y - 0.5), control: CGPoint(x: x + w * 0.4, y: y - len * 0.5))
            icicles.closeSubpath()
        }
    }

    /// The Dock is a full-screen window, so estimate its visible bar from Dock preferences.
    static func dockRect(for screen: NSScreen) -> CGRect? {
        let f = screen.frame, v = screen.visibleFrame
        let inset = v.minY - f.minY
        guard inset > 20 else { return nil } // Док скрыт или сбоку
        let prefs = UserDefaults(suiteName: "com.apple.dock")
        let tsize = prefs?.double(forKey: "tilesize") ?? 0
        let tile = tsize > 0 ? CGFloat(tsize) : inset - 14
        let apps = prefs?.array(forKey: "persistent-apps") as? [[String: Any]] ?? []
        let others = prefs?.array(forKey: "persistent-others")?.count ?? 0
        let pinned = Set(apps.compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String })
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !pinned.contains($0.bundleIdentifier ?? "")
                && $0.bundleIdentifier != "com.apple.finder"
        }.count
        let count = 1 + apps.count + running + others + 1
        let separators = 1 + (running > 0 ? 1 : 0)
        let width = min(f.width - 16, CGFloat(count) * tile * 1.02 + CGFloat(separators) * tile * 0.4 + tile * 0.5)
        let top = f.minY + inset - 3
        return CGRect(x: f.midX - width / 2, y: f.minY + 4, width: width, height: top - f.minY - 4)
    }
}

// MARK: - Overlay window (one per screen)

@MainActor
final class SnowOverlay {
    let screen: NSScreen
    private let window: NSWindow
    private let root: CALayer
    private let snow = CAEmitterLayer()
    private let caps = CAShapeLayer()
    private let ice = CAShapeLayer()
    private let garland = CALayer()
    private var snowOn = false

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
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let host = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        host.wantsLayer = true
        window.contentView = host
        root = host.layer!

        caps.fillColor = NSColor.white.cgColor
        caps.strokeColor = NSColor(red: 0.78, green: 0.86, blue: 1, alpha: 0.9).cgColor
        caps.lineWidth = 0.6
        caps.shadowColor = NSColor(red: 0.35, green: 0.5, blue: 0.85, alpha: 1).cgColor
        caps.shadowOpacity = 0.45
        caps.shadowRadius = 2
        caps.shadowOffset = CGSize(width: 0, height: -1)

        ice.fillColor = NSColor(red: 0.9, green: 0.96, blue: 1, alpha: 0.85).cgColor
        ice.strokeColor = NSColor(red: 0.6, green: 0.78, blue: 1, alpha: 0.8).cgColor
        ice.lineWidth = 0.5

        [ice, caps, snow, garland].forEach {
            $0.frame = root.bounds
            root.addSublayer($0)
        }
        snow.emitterShape = .line
        snow.emitterMode = .outline
        snow.birthRate = 0

        window.orderFrontRegardless()
    }

    func close() {
        window.orderOut(nil)
        window.close()
    }

    func configureSnow(on: Bool, intensity: Double, wind: Double, bigFlakes: Bool) {
        let w = root.bounds.width, h = root.bounds.height
        guard on else { snow.birthRate = 0; snowOn = false; return }
        let area = Float(w / 1440)
        let life = Float(h / 62 + 3)

        let dust = CAEmitterCell()
        dust.contents = SnowArt.dot
        dust.birthRate = Float(3 + 30 * intensity) * area
        dust.lifetime = life
        dust.velocity = 72
        dust.velocityRange = 22
        dust.emissionLongitude = -.pi / 2
        dust.emissionRange = .pi / 10
        dust.yAcceleration = -3
        dust.xAcceleration = CGFloat(wind * 16)
        dust.scale = 0.2
        dust.scaleRange = 0.13
        dust.alphaRange = 0.45
        dust.spinRange = 1

        var cells = [dust]
        if bigFlakes {
            let flake = CAEmitterCell()
            flake.contents = SnowArt.crystal
            flake.birthRate = Float(0.6 + 4.5 * intensity) * area
            flake.lifetime = life
            flake.velocity = 80
            flake.velocityRange = 18
            flake.emissionLongitude = -.pi / 2
            flake.emissionRange = .pi / 12
            flake.xAcceleration = CGFloat(wind * 20)
            flake.scale = 0.32
            flake.scaleRange = 0.16
            flake.spin = 0.4
            flake.spinRange = 1.6
            flake.alphaRange = 0.3
            cells.append(flake)
        }
        snow.emitterPosition = CGPoint(x: w / 2 - CGFloat(wind) * w * 0.22, y: h + 24)
        snow.emitterSize = CGSize(width: w * (1 + CGFloat(abs(wind)) * 0.45), height: 1)
        snow.emitterCells = cells
        snow.birthRate = 1
        if !snowOn {
            // Сразу заполняем экран, будто снег уже идёт.
            snow.beginTime = CACurrentMediaTime() - CFTimeInterval(life)
            snowOn = true
        }
    }

    func update(caps capPath: CGPath, icicles icePath: CGPath) {
        if let old = caps.path, old == capPath, let oldIce = ice.path, oldIce == icePath { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        caps.path = capPath
        caps.shadowPath = capPath
        ice.path = icePath
        CATransaction.commit()
    }

    func burst(x0: CGFloat, x1: CGFloat, y: CGFloat, h: CGFloat) {
        let e = CAEmitterLayer()
        e.frame = root.bounds
        e.emitterShape = .line
        e.emitterMode = .outline
        e.emitterPosition = CGPoint(x: (x0 + x1) / 2, y: y + h / 2)
        e.emitterSize = CGSize(width: x1 - x0, height: 1)
        let c = CAEmitterCell()
        c.contents = SnowArt.dot
        c.birthRate = Float((x1 - x0) * 0.25 * h)
        c.lifetime = 1.6
        c.velocity = 40
        c.velocityRange = 50
        c.emissionLongitude = .pi / 2
        c.emissionRange = .pi
        c.yAcceleration = -600
        c.scale = 0.24
        c.scaleRange = 0.14
        c.alphaSpeed = -0.5
        e.emitterCells = [c]
        e.beginTime = CACurrentMediaTime()
        root.addSublayer(e)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { e.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { e.removeFromSuperlayer() }
    }

    func setGarland(_ on: Bool) {
        garland.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard on else { return }
        let f = screen.frame, v = screen.visibleFrame
        let w = root.bounds.width
        let top = root.bounds.height - max(0, f.maxY - v.maxY)
        let spacing: CGFloat = 58, sag: CGFloat = 20

        let wire = CAShapeLayer()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -10, y: top - 1))
        var x: CGFloat = -10
        var bulbs: [CGPoint] = []
        while x < w + 10 {
            path.addQuadCurve(to: CGPoint(x: x + spacing, y: top - 1), control: CGPoint(x: x + spacing / 2, y: top - 1 - sag))
            bulbs.append(CGPoint(x: x + spacing / 2, y: top - 1 - sag / 2))
            x += spacing
        }
        wire.path = path
        wire.fillColor = nil
        wire.strokeColor = NSColor(red: 0.12, green: 0.28, blue: 0.16, alpha: 0.95).cgColor
        wire.lineWidth = 1.4
        garland.addSublayer(wire)

        let colors: [NSColor] = [.systemRed, .systemYellow, .systemGreen, .systemBlue, .systemPink, .systemOrange, .systemPurple]
        for (i, p) in bulbs.enumerated() {
            let color = colors[i % colors.count].cgColor
            let bulb = CALayer()
            bulb.bounds = CGRect(x: 0, y: 0, width: 8, height: 12)
            bulb.position = CGPoint(x: p.x, y: p.y - 7)
            bulb.cornerRadius = 4
            bulb.backgroundColor = color
            bulb.shadowColor = color
            bulb.shadowRadius = 7
            bulb.shadowOpacity = 1
            bulb.shadowOffset = .zero

            let cap = CALayer()
            cap.frame = CGRect(x: 2, y: 9, width: 4, height: 4)
            cap.cornerRadius = 1
            cap.backgroundColor = NSColor(white: 0.25, alpha: 1).cgColor
            bulb.addSublayer(cap)

            let blink = CABasicAnimation(keyPath: "opacity")
            blink.fromValue = 1
            blink.toValue = 0.25
            blink.duration = Double.random(in: 0.5...1.4)
            blink.autoreverses = true
            blink.repeatCount = .infinity
            blink.beginTime = CACurrentMediaTime() + Double.random(in: 0...1.5)
            blink.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            bulb.add(blink, forKey: "blink")
            garland.addSublayer(bulb)
        }
    }
}

// MARK: - Snowflake images

enum SnowArt {
    static let dot: CGImage = {
        let s = 32
        let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = [CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                      CGColor(red: 1, green: 1, blue: 1, alpha: 0.6),
                      CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
        let c = CGPoint(x: 16, y: 16)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: 16, options: [])
        return ctx.makeImage()!
    }()

    static let crystal: CGImage = {
        let s = 56
        let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
        ctx.setLineWidth(3)
        ctx.setLineCap(.round)
        ctx.setShadow(offset: .zero, blur: 3, color: CGColor(red: 0.7, green: 0.85, blue: 1, alpha: 0.9))
        ctx.translateBy(x: 28, y: 28)
        for i in 0..<6 {
            ctx.saveGState()
            ctx.rotate(by: CGFloat(i) * .pi / 3)
            ctx.move(to: .zero); ctx.addLine(to: CGPoint(x: 0, y: 22))
            for (y, l) in [(CGFloat(9), CGFloat(6)), (15, 4.5)] {
                ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: -l, y: y + l))
                ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: l, y: y + l))
            }
            ctx.strokePath()
            ctx.restoreGState()
        }
        return ctx.makeImage()!
    }()
}
