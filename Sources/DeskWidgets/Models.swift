import Foundation

enum WidgetBackground: String, Codable, CaseIterable, Identifiable {
    case glass, none
    var id: String { rawValue }
    var title: String { self == .glass ? "Стекло" : "Прозрачный" }
}

enum JSONValue: Codable, Hashable {
    case string(String), number(Double), bool(Bool), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else { self = .string(try c.decode(String.self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    var any: Any {
        switch self {
        case .string(let v): return v
        case .number(let v): return v
        case .bool(let v): return v
        case .null: return NSNull()
        }
    }
    var string: String {
        switch self {
        case .string(let v): return v
        case .number(let v): return v == v.rounded() ? String(Int(v)) : String(v)
        case .bool(let v): return v ? "true" : "false"
        case .null: return ""
        }
    }
    var number: Double { if case .number(let v) = self { return v }; return Double(string) ?? 0 }
    var bool: Bool { if case .bool(let v) = self { return v }; return false }
}

/// One user-adjustable parameter declared in widget.json -> "settings".
struct WidgetSettingField: Codable, Hashable, Identifiable {
    var key: String
    var type: String          // select | range | color | toggle | text | number
    var label: String?
    var `default`: JSONValue?
    var options: [[String]]?
    var min: Double?
    var max: Double?
    var step: Double?
    var id: String { key }
}

struct WidgetManifest: Codable, Hashable {
    var id: String
    var name: String
    var summary: String
    var icon: String
    var category: String
    var width: Double
    var height: Double
    var background: WidgetBackground
    var cornerRadius: Double
    var author: String?
    var settings: [WidgetSettingField] = []

    init(id: String, name: String, summary: String, icon: String, category: String,
         width: Double, height: Double, background: WidgetBackground = .glass,
         cornerRadius: Double = 22, author: String? = nil) {
        self.id = id; self.name = name; self.summary = summary; self.icon = icon
        self.category = category; self.width = width; self.height = height
        self.background = background; self.cornerRadius = cornerRadius; self.author = author
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Без названия"
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "sparkles"
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "Мои"
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 280
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 180
        background = try c.decodeIfPresent(WidgetBackground.self, forKey: .background) ?? .glass
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 22
        author = try c.decodeIfPresent(String.self, forKey: .author)
        settings = (try? c.decodeIfPresent([WidgetSettingField].self, forKey: .settings)) ?? []
    }

    var defaultSettings: [String: JSONValue] {
        var d: [String: JSONValue] = [:]
        for f in settings { d[f.key] = f.default ?? .null }
        return d
    }
}

struct WidgetDefinition: Identifiable, Hashable {
    var manifest: WidgetManifest
    var html: String
    var isBuiltIn: Bool
    /// Folder on disk for user widgets (contains index.html + widget.json + assets).
    var folder: URL?
    var id: String { manifest.id }
}

enum WidgetLevel: String, Codable, CaseIterable, Identifiable {
    case desktop, normal, floating
    var id: String { rawValue }
    var title: String {
        switch self {
        case .desktop: return "На столе"
        case .normal: return "Как окно"
        case .floating: return "Поверх всех"
        }
    }
}

struct WidgetInstance: Codable, Identifiable, Hashable {
    var id = UUID()
    var widgetId: String
    var x: Double
    var y: Double
    var opacity: Double = 1
    var level: WidgetLevel = .desktop
    var locked = false
    var scale: Double = 1
    var settings: [String: JSONValue]? = nil
}
