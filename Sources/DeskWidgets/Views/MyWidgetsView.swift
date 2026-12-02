import SwiftUI

struct MyWidgetsView: View {
    @EnvironmentObject var store: WidgetStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Мои виджеты", subtitle: "Виджеты, которые вы создали или импортировали.") {
                    HStack {
                        Button { store.openWidgetsFolder() } label: { Label("Папка", systemImage: "folder") }
                        Button { store.importHTML() } label: { Label("Импорт", systemImage: "square.and.arrow.down") }
                        Button {
                            store.editor.newWidget()
                            store.route = .editor
                        } label: { Label("Новый виджет", systemImage: "plus") }
                        .buttonStyle(.borderedProminent)
                    }
                    .controlSize(.large)
                }

                if store.custom.isEmpty {
                    ContentUnavailableView {
                        Label("Здесь появятся ваши виджеты", systemImage: "chevron.left.forwardslash.chevron.right")
                    } description: {
                        Text("Виджет — это обычная HTML-страница. Откройте редактор, выберите шаблон и посмотрите результат в живом предпросмотре.")
                    } actions: {
                        Button("Открыть редактор") {
                            store.editor.newWidget()
                            store.route = .editor
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Как это работает?") { store.route = .docs }
                    }
                    .frame(maxWidth: .infinity, minHeight: 360)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 270, maximum: 380), spacing: 18)], spacing: 18) {
                        ForEach(store.custom) { def in
                            CustomWidgetCard(def: def)
                        }
                    }
                }
            }
            .padding(28)
        }
        .navigationTitle("Мои виджеты")
    }
}

struct CustomWidgetCard: View {
    @EnvironmentObject var store: WidgetStore
    let def: WidgetDefinition
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                WallpaperBackground(seed: abs(def.id.hashValue))
                WidgetFrame(manifest: def.manifest, html: def.html, folder: def.folder,
                            maxSize: CGSize(width: 250, height: 150), scope: "preview.\(def.id)")
            }
            .frame(height: 190)
            .clipped()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: def.manifest.icon).foregroundStyle(.tint)
                    Text(def.manifest.name).font(.headline)
                    Spacer()
                    Text("\(Int(def.manifest.width))×\(Int(def.manifest.height))")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack {
                    Button { store.add(def) } label: { Label("На стол", systemImage: "plus") }
                        .buttonStyle(.borderedProminent)
                    Button {
                        store.editor.load(def, asCopy: false)
                        store.route = .editor
                    } label: { Label("Изменить", systemImage: "pencil") }
                    Spacer()
                    Menu {
                        Button("Показать в Finder", systemImage: "folder") {
                            if let f = def.folder { NSWorkspace.shared.activateFileViewerSelecting([f]) }
                        }
                        Button("Дублировать", systemImage: "plus.square.on.square") {
                            store.editor.load(def, asCopy: true)
                            store.route = .editor
                        }
                        Divider()
                        Button("Удалить", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                }
            }
            .padding(14)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.08)))
        .confirmationDialog("Удалить «\(def.manifest.name)»?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) { store.deleteCustom(def) }
        } message: {
            Text("Папка виджета будет перемещена в Корзину, а его копии убраны с рабочего стола.")
        }
    }
}
