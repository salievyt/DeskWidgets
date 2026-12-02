import SwiftUI

struct GalleryView: View {
    @EnvironmentObject var store: WidgetStore
    @State private var category = "Все"
    @State private var query = ""

    private var items: [WidgetDefinition] {
        store.builtIns.filter { def in
            (category == "Все" || def.manifest.category == category) &&
            (query.isEmpty || def.manifest.name.localizedCaseInsensitiveContains(query)
                || def.manifest.summary.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                hero
                HStack(spacing: 8) {
                    ForEach(["Все"] + BuiltInWidgets.categories, id: \.self) { c in
                        Chip(title: c, selected: category == c) {
                            withAnimation(.snappy) { category = c }
                        }
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270, maximum: 380), spacing: 18)], spacing: 18) {
                    ForEach(items) { def in
                        WidgetCard(def: def)
                    }
                }
                if items.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .padding(28)
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Поиск виджетов")
        .navigationTitle("Галерея")
    }

    private var hero: some View {
        ZStack(alignment: .leading) {
            WallpaperBackground(seed: 3)
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Виджеты для рабочего стола")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("Выберите готовый виджет или создайте свой на HTML, CSS и JavaScript.\nПеретаскивайте их с зажатой ⌘ или в режиме перемещения.")
                        .font(.callout)
                        .opacity(0.85)
                    HStack {
                        Button {
                            store.editor.newWidget()
                            store.route = .editor
                        } label: {
                            Label("Создать свой виджет", systemImage: "chevron.left.forwardslash.chevron.right")
                                .padding(.horizontal, 6).padding(.vertical, 2)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.white.opacity(0.25))
                        Button {
                            store.layoutMode.toggle()
                        } label: {
                            Label(store.layoutMode ? "Готово" : "Расставить виджеты", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                                .padding(.horizontal, 6).padding(.vertical, 2)
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    }
                    .controlSize(.large)
                    .padding(.top, 6)
                }
                .foregroundStyle(.white)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    WidgetFrame(manifest: BuiltInWidgets.analogClock.manifest, html: BuiltInWidgets.analogClock.html,
                                maxSize: CGSize(width: 120, height: 120), scope: "hero.analog")
                    WidgetFrame(manifest: BuiltInWidgets.digitalClock.manifest, html: BuiltInWidgets.digitalClock.html,
                                maxSize: CGSize(width: 220, height: 120), scope: "hero.clock")
                }
                .padding(.trailing, 8)
            }
            .padding(30)
        }
        .frame(height: 210)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct WidgetCard: View {
    let def: WidgetDefinition
    @EnvironmentObject var store: WidgetStore
    @State private var hover = false

    var body: some View {
        let count = store.count(of: def)
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                WallpaperBackground(seed: abs(def.id.hashValue))
                WidgetFrame(manifest: def.manifest, html: def.html, folder: def.folder,
                            maxSize: CGSize(width: 250, height: 150), scope: "preview.\(def.id)")
                    .scaleEffect(hover ? 1.04 : 1)
            }
            .frame(height: 190)
            .clipped()

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: def.manifest.icon)
                        .foregroundStyle(.tint)
                        .frame(width: 20)
                    Text(def.manifest.name).font(.headline)
                    Spacer()
                    if count > 0 {
                        Text("на столе · \(count)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.green.opacity(0.18), in: Capsule())
                            .foregroundStyle(.green)
                    }
                }
                Text(def.manifest.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
                HStack {
                    Button {
                        store.add(def)
                    } label: {
                        Label("Добавить", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Menu {
                        Button("Открыть копию в редакторе", systemImage: "chevron.left.forwardslash.chevron.right") {
                            store.editor.load(def, asCopy: def.isBuiltIn)
                            store.route = .editor
                        }
                        if !def.isBuiltIn {
                            Button("Удалить", systemImage: "trash", role: .destructive) { store.deleteCustom(def) }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .padding(.horizontal, 6)
                }
            }
            .padding(14)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.08)))
        .shadow(color: .black.opacity(hover ? 0.18 : 0.06), radius: hover ? 16 : 6, y: hover ? 8 : 2)
        .offset(y: hover ? -2 : 0)
        .animation(.spring(duration: 0.3), value: hover)
        .onHover { hover = $0 }
    }
}
