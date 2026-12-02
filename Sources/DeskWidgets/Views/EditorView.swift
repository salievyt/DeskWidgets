import SwiftUI

struct EditorView: View {
    @EnvironmentObject var store: WidgetStore
    @ObservedObject var editor: EditorModel

    static let icons = ["sparkles", "star.fill", "heart.fill", "bolt.fill", "flame.fill", "leaf.fill",
                        "moon.stars.fill", "sun.max.fill", "cloud.fill", "music.note", "gamecontroller.fill",
                        "chart.bar.fill", "clock.fill", "calendar", "note.text", "cpu", "globe",
                        "paintpalette.fill", "cup.and.saucer.fill", "terminal.fill", "photo.fill", "bitcoinsign.circle.fill"]

    private var isDirty: Bool { editor.savedHTML != editor.html }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HSplitView {
                VStack(spacing: 0) {
                    HStack {
                        Label("index.html", systemImage: "doc.text").font(.caption.weight(.semibold))
                        if isDirty { Circle().fill(.orange).frame(width: 6, height: 6) }
                        Spacer()
                        Text("Tab — отступ · ⌘Z — отмена").font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color(red: 0.14, green: 0.14, blue: 0.16))
                    .foregroundStyle(.white.opacity(0.8))
                    CodeEditor(text: $editor.html)
                }
                .frame(minWidth: 380, idealWidth: 560)

                preview
                    .frame(minWidth: 320, idealWidth: 420)
            }
        }
        .task(id: editor.html) {
            try? await Task.sleep(for: .milliseconds(450))
            if !Task.isCancelled { editor.previewHTML = editor.html }
        }
        .navigationTitle(editor.editingId == nil ? "Новый виджет" : editor.name)
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Menu {
                    ForEach(Self.icons, id: \.self) { name in
                        Button { editor.icon = name } label: { Label(name, systemImage: name) }
                    }
                } label: {
                    Image(systemName: editor.icon)
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .foregroundStyle(.tint)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("Иконка виджета")

                VStack(alignment: .leading, spacing: 2) {
                    TextField("Название", text: $editor.name)
                        .textFieldStyle(.plain)
                        .font(.title2.weight(.semibold))
                    TextField("Короткое описание (необязательно)", text: $editor.summary)
                        .textFieldStyle(.plain)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    ForEach(Templates.all) { t in
                        Button { editor.applyTemplate(t) } label: { Label(t.name, systemImage: t.icon) }
                    }
                } label: {
                    Label("Шаблоны", systemImage: "wand.and.stars")
                }
                .fixedSize()

                Button { store.saveFromEditor(addToDesktop: false) } label: {
                    Label("Сохранить", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s")

                Button { store.saveFromEditor(addToDesktop: true) } label: {
                    Label("Сохранить и добавить", systemImage: "macwindow.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("s", modifiers: [.command, .shift])
            }
            .controlSize(.large)

            HStack(spacing: 22) {
                sizeField("Ширина", value: $editor.width)
                sizeField("Высота", value: $editor.height)
                HStack(spacing: 6) {
                    Text("Фон").foregroundStyle(.secondary)
                    Picker("", selection: $editor.background) {
                        ForEach(WidgetBackground.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                HStack(spacing: 6) {
                    Text("Скругление").foregroundStyle(.secondary)
                    Slider(value: $editor.cornerRadius, in: 0...min(editor.width, editor.height) / 2)
                        .frame(width: 110)
                    Text("\(Int(editor.cornerRadius))").monospacedDigit().foregroundStyle(.secondary).frame(width: 28)
                }
                Spacer()
            }
            .font(.callout)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }

    private func sizeField(_ title: String, value: Binding<Double>) -> some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(.secondary)
            TextField("", value: value, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 60)
                .multilineTextAlignment(.trailing)
            Stepper("", value: value, in: 60...1200, step: 10).labelsHidden()
        }
    }

    private var preview: some View {
        GeometryReader { geo in
            ZStack {
                WallpaperBackground(seed: 0)
                WidgetFrame(
                    manifest: editor.manifest(id: editor.editingId ?? "draft"),
                    html: editor.previewHTML,
                    folder: editor.folder,
                    maxSize: CGSize(width: geo.size.width - 48, height: geo.size.height - 110),
                    scope: "editor.\(editor.editingId ?? "draft")",
                    interactive: true)
                    .id(editor.previewNonce)
            }
            .overlay(alignment: .top) {
                HStack {
                    Label("Живой предпросмотр", systemImage: "eye")
                    Text("\(Int(editor.width))×\(Int(editor.height))").monospacedDigit().opacity(0.7)
                    Spacer()
                    Button { editor.previewNonce += 1 } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless)
                        .help("Перезапустить предпросмотр")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.black.opacity(0.25), in: Capsule())
                .padding(14)
            }
            .overlay(alignment: .bottom) {
                Text("Правый клик по предпросмотру → «Inspect Element» открывает веб-инспектор")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(12)
            }
        }
    }
}
