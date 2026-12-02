import SwiftUI
import WebKit

/// Live WKWebView preview of a widget's HTML.
struct WidgetWebPreview: NSViewRepresentable {
    var html: String
    var folder: URL?
    var zoom: CGFloat = 1
    var scope: String
    var settings: [String: JSONValue] = [:]

    final class Coordinator { var lastHTML = ""; var lastSettings: [String: JSONValue] = [:] }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WidgetWebView {
        let wv = WidgetWeb.make(scope: scope, settings: settings)
        context.coordinator.lastSettings = settings
        wv.pageZoom = zoom
        WidgetWeb.load(wv, html: html, folder: folder)
        context.coordinator.lastHTML = html
        return wv
    }

    func updateNSView(_ wv: WidgetWebView, context: Context) {
        if wv.pageZoom != zoom { wv.pageZoom = zoom }
        if context.coordinator.lastHTML != html {
            context.coordinator.lastHTML = html
            WidgetWeb.load(wv, html: html, folder: folder)
        }
        if context.coordinator.lastSettings != settings {
            context.coordinator.lastSettings = settings
            WidgetWeb.push(wv, settings: settings)
        }
    }

    static func dismantleNSView(_ wv: WidgetWebView, coordinator: Coordinator) {
        WidgetWeb.teardown(wv)
    }
}

/// A widget rendered as it looks on the desktop (glass + rounded corners), scaled to fit.
struct WidgetFrame: View {
    let manifest: WidgetManifest
    let html: String
    var folder: URL?
    var maxSize: CGSize
    var scope: String
    var interactive = false
    var settings: [String: JSONValue]? = nil

    var body: some View {
        let s = min(1, maxSize.width / manifest.width, maxSize.height / manifest.height)
        let w = manifest.width * s, h = manifest.height * s
        let shape = RoundedRectangle(cornerRadius: manifest.cornerRadius * s, style: .continuous)
        WidgetWebPreview(html: html, folder: folder, zoom: s, scope: scope,
                         settings: settings ?? manifest.defaultSettings)
            .frame(width: w, height: h)
            .background {
                if manifest.background == .glass {
                    shape.fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                }
            }
            .clipShape(shape)
            .overlay {
                if manifest.background == .glass { shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5) }
            }
            .shadow(color: .black.opacity(manifest.background == .glass ? 0.25 : 0.15), radius: 10, y: 4)
            .allowsHitTesting(interactive)
    }
}

/// Wallpaper-like gradient used behind previews.
struct WallpaperBackground: View {
    var seed: Int = 0
    private static let palettes: [[Color]] = [
        [Color(red: 0.16, green: 0.12, blue: 0.42), Color(red: 0.52, green: 0.20, blue: 0.56), Color(red: 0.96, green: 0.52, blue: 0.38)],
        [Color(red: 0.05, green: 0.20, blue: 0.38), Color(red: 0.10, green: 0.45, blue: 0.62), Color(red: 0.35, green: 0.80, blue: 0.75)],
        [Color(red: 0.25, green: 0.08, blue: 0.20), Color(red: 0.70, green: 0.20, blue: 0.35), Color(red: 1.00, green: 0.66, blue: 0.40)],
        [Color(red: 0.07, green: 0.10, blue: 0.20), Color(red: 0.22, green: 0.28, blue: 0.62), Color(red: 0.62, green: 0.45, blue: 0.95)],
    ]

    var body: some View {
        let p = Self.palettes[abs(seed) % Self.palettes.count]
        ZStack {
            LinearGradient(colors: p, startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(p[2].opacity(0.55)).frame(width: 260).blur(radius: 70).offset(x: 120, y: -60)
            Circle().fill(p[0].opacity(0.8)).frame(width: 220).blur(radius: 60).offset(x: -140, y: 80)
        }
        .clipped()
    }
}

struct Toast: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
    }
}

struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 28, weight: .bold, design: .rounded))
                Text(subtitle).foregroundStyle(.secondary)
            }
            Spacer()
            trailing
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.medium))
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: Capsule())
                .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}
