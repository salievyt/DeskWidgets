import SwiftUI

struct DesktopView: View {
    @EnvironmentObject var store: WidgetStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "На рабочем столе",
                           subtitle: "Виджеты, которые сейчас размещены. Настройте прозрачность, размер и слой.") {
                    if !store.instances.isEmpty {
                        HStack {
                            Toggle(isOn: $store.layoutMode) {
                                Label("Режим перемещения", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                            }
                            .toggleStyle(.button)
                            Toggle(isOn: $store.snapping) {
                                Label("Привязка", systemImage: "rectangle.split.3x1")
                            }
                            .toggleStyle(.button)
                            .help("Виджеты прилипают к краям и центрам друг друга. ⌥ при перетаскивании — временно отключить")
                            Menu {
                                Button("Убрать все виджеты", role: .destructive) { store.removeAll() }
                            } label: { Image(systemName: "ellipsis.circle") }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        }
                        .controlSize(.large)
                    }
                }

                if store.instances.isEmpty {
                    ContentUnavailableView {
                        Label("Пока пусто", systemImage: "macwindow.on.rectangle")
                    } description: {
                        Text("Добавьте виджеты из галереи — они появятся прямо на рабочем столе.")
                    } actions: {
                        Button("Открыть галерею") { store.route = .gallery }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 360)
                } else {
                    VStack(spacing: 12) {
                        ForEach(store.instances) { inst in
                            if let def = store.definition(for: inst.widgetId) {
                                InstanceRow(instance: inst, def: def)
                            }
                        }
                    }
                }
            }
            .padding(28)
        }
        .navigationTitle("На рабочем столе")
    }
}

struct InstanceRow: View {
    @EnvironmentObject var store: WidgetStore
    let instance: WidgetInstance
    let def: WidgetDefinition

    private func binding<T>(_ kp: WritableKeyPath<WidgetInstance, T>) -> Binding<T> {
        Binding(get: { instance[keyPath: kp] }, set: { v in
            var i = instance
            i[keyPath: kp] = v
            store.update(i)
        })
    }

    private var isConfiguring: Bool { store.configuring.contains(instance.id) }

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 18) {
            ZStack {
                WallpaperBackground(seed: abs(def.id.hashValue))
                WidgetFrame(manifest: def.manifest, html: def.html, folder: def.folder,
                            maxSize: CGSize(width: 120, height: 80), scope: "row.\(instance.id)",
                            settings: DesktopWidgetController.effective(instance, def))
            }
            .frame(width: 140, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: def.manifest.icon).foregroundStyle(.tint)
                    Text(def.manifest.name).font(.headline)
                    if instance.locked {
                        Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !def.manifest.settings.isEmpty {
                        Button {
                            withAnimation(.snappy) {
                                if isConfiguring { store.configuring.remove(instance.id) } else { store.configuring.insert(instance.id) }
                            }
                        } label: { Label("Настроить", systemImage: "slider.horizontal.3") }
                        .buttonStyle(.bordered)
                        .tint(isConfiguring ? .accentColor : nil)
                    }
                    Button { store.reveal(instance.id) } label: { Image(systemName: "eye") }
                        .help("Подсветить на столе")
                    Button { store.reload(instance.id) } label: { Image(systemName: "arrow.clockwise") }
                        .help("Перезагрузить")
                    Toggle(isOn: binding(\.locked)) { Image(systemName: instance.locked ? "lock.fill" : "lock.open") }
                        .toggleStyle(.button)
                        .help("Закрепить на месте")
                    Button(role: .destructive) { withAnimation { store.remove(instance.id) } } label: {
                        Image(systemName: "trash")
                    }
                    .help("Убрать с рабочего стола")
                }
                .buttonStyle(.borderless)

                HStack(spacing: 20) {
                    Picker("", selection: binding(\.level)) {
                        ForEach(WidgetLevel.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)

                    LabeledSlider(icon: "circle.lefthalf.filled", value: binding(\.opacity), range: 0.2...1,
                                  label: "\(Int(instance.opacity * 100))%")
                    LabeledSlider(icon: "arrow.up.left.and.arrow.down.right", value: binding(\.scale), range: 0.5...2,
                                  label: String(format: "×%.2g", instance.scale))
                }
            }
        }
        if isConfiguring {
            Divider().padding(.top, 14)
            WidgetSettingsForm(instance: instance, def: def)
        }
      }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.07)))
    }
}

struct LabeledSlider: View {
    let icon: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(.secondary)
            Slider(value: $value, in: range).frame(minWidth: 90, maxWidth: 160)
            Text(label).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 38, alignment: .leading)
        }
    }
}

/// Form generated from a widget's settings schema.
struct WidgetSettingsForm: View {
    @EnvironmentObject var store: WidgetStore
    let instance: WidgetInstance
    let def: WidgetDefinition

    private func value(_ f: WidgetSettingField) -> JSONValue {
        instance.settings?[f.key] ?? f.default ?? .null
    }
    private func set(_ f: WidgetSettingField, _ v: JSONValue) { store.setSetting(instance.id, key: f.key, value: v) }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 26, alignment: .leading)], alignment: .leading, spacing: 12) {
            ForEach(def.manifest.settings) { f in
                HStack(spacing: 10) {
                    Text(f.label ?? f.key).foregroundStyle(.secondary).frame(width: 150, alignment: .leading)
                    control(f)
                }
            }
        }
        .font(.callout)
        .padding(.top, 12)
    }

    @ViewBuilder private func control(_ f: WidgetSettingField) -> some View {
        switch f.type {
        case "select":
            Picker("", selection: Binding(get: { value(f).string }, set: { set(f, .string($0)) })) {
                ForEach(f.options ?? [], id: \.self) { o in Text(o.count > 1 ? o[1] : o.first ?? "").tag(o.first ?? "") }
            }
            .labelsHidden()
        case "range":
            let lo = f.min ?? 0, hi = f.max ?? 100, step = f.step ?? 1
            HStack {
                Slider(value: Binding(get: { value(f).number }, set: { set(f, .number(($0 / step).rounded() * step)) }), in: lo...hi)
                Text(step >= 1 ? String(Int(value(f).number)) : String(format: "%.2f", value(f).number))
                    .monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
            }
        case "color":
            ColorPicker("", selection: Binding(get: { Color(hex: value(f).string) }, set: { set(f, .string($0.hex)) }), supportsOpacity: false)
                .labelsHidden()
        case "toggle":
            Toggle("", isOn: Binding(get: { value(f).bool }, set: { set(f, .bool($0)) })).labelsHidden().toggleStyle(.switch)
        case "number":
            TextField("", value: Binding(get: { value(f).number }, set: { set(f, .number($0)) }), format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 90)
        default:
            TextField("", text: Binding(get: { value(f).string }, set: { set(f, .string($0)) }))
                .textFieldStyle(.roundedBorder)
        }
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        let v = UInt64(s, radix: 16) ?? 0xFFFFFF
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
    var hex: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .white
        return String(format: "#%02x%02x%02x", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}
