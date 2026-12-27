import SwiftUI
import UniformTypeIdentifiers

/// Area principale: contenuto della cartella + barra del percorso + barra di stato.
struct BrowserDetailView: View {
    @EnvironmentObject private var model: BrowserModel
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.isConnected {
                Divider()
                PathBarView()
                Divider()
                StatusBarView()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.connectionState {
        case .disconnected:
            WelcomeView()
        case .connecting:
            VStack(spacing: 12) {
                ProgressView()
                Text("Connessione a \(model.profile?.endpointDescription ?? "")…")
                    .foregroundStyle(.secondary)
                Button("Annulla") { model.disconnect() }
            }
        case .connected:
            folderContent
                .overlay {
                    if model.displayedItems.isEmpty && !model.isLoading {
                        Text(model.searchText.isEmpty ? LocalizedStringKey("Cartella vuota") : LocalizedStringKey("Nessun risultato"))
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .top) {
                    if model.isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .padding(8)
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if dropTargeted {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color.accentColor, lineWidth: 3)
                            .padding(2)
                            .allowsHitTesting(false)
                    }
                }
                .dropDestination(for: DropPayload.self) { payloads, _ in
                    model.handleDrop(payloads, into: model.currentPath)
                } isTargeted: { dropTargeted = $0 }
        }
    }

    @ViewBuilder
    private var folderContent: some View {
        switch model.viewMode {
        case .list: FileListView()
        case .icons: FileIconView()
        }
    }
}

// MARK: - Vista elenco

struct FileListView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        Table(of: RemoteItem.self, selection: $model.selection, sortOrder: $model.sortOrder) {
            TableColumn("Nome", value: \.name, comparator: .localizedStandard) { item in
                HStack(spacing: 6) {
                    FileIcon(item: item, size: 16)
                    Text(item.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(item.isHidden ? .secondary : .primary)
                    if model.loadingChildren.contains(item.path) {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
            }
            .width(min: 160, ideal: 300)

            TableColumn("Data di modifica", value: \.sortDate) { item in
                Text(Formatters.date(item.modified))
                    .foregroundStyle(.secondary)
            }
            .width(min: 110, ideal: 170)

            TableColumn("Dimensione", value: \.sortSize) { item in
                Text(item.sizeDescription)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 60, ideal: 80)

            TableColumn("Tipo", value: \.kindDescription) { item in
                Text(item.kindDescription)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .width(min: 70, ideal: 130)

            TableColumn("Permessi", value: \.permissionsString) { item in
                Text(item.permissionsString)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .width(min: 80, ideal: 95)

            TableColumn("Proprietario", value: \.owner) { item in
                Text(item.owner)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .width(min: 60, ideal: 90)
        } rows: {
            ForEach(model.displayedItems) { item in
                FileRow(item: item, model: model, tree: model.showsTree)
            }
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: RemoteItem.ID.self) { ids in
            ItemContextMenu(ids: ids)
        } primaryAction: { ids in
            model.open(ids: ids)
        }
        .onKeyPress(.space) {
            model.quickLookSelection()
            return .handled
        }
    }
}

/// Riga della vista a elenco: le cartelle hanno la freccetta per vederne il contenuto
/// senza entrarci (vista ramificata come nel Finder); il contenuto si legge solo all'apertura.
private struct FileRow: TableRowContent {
    typealias TableRowValue = RemoteItem
    let item: RemoteItem
    let model: BrowserModel
    let tree: Bool
    /// Contenuto già letto della cartella.
    let children: [RemoteItem]
    /// Tutto il ramo visibile sotto la cartella: tenerlo qui fa sì che la tabella ridisegni
    /// la riga anche quando cambia il contenuto di una sottocartella aperta.
    let branch: [RemoteItem]

    init(item: RemoteItem, model: BrowserModel, tree: Bool) {
        self.item = item
        self.model = model
        self.tree = tree
        self.children = tree && item.isExpandableFolder ? model.displayedChildren(of: item.path) : []
        self.branch = tree && item.isExpandableFolder && model.isExpanded(item) ? model.visibleBranch(under: item.path) : []
    }

    @TableRowBuilder<RemoteItem>
    var tableRowBody: some TableRowContent<RemoteItem> {
        if tree && item.isExpandableFolder {
            DisclosureTableRow(item, isExpanded: Binding(
                get: { model.isExpanded(item) },
                set: { model.setExpanded(item, $0) }
            )) {
                ForEach(children) { child in
                    FileRow(item: child, model: model, tree: tree)
                }
            }
            .itemProvider { model.dragProvider(for: item) }
            .dropDestination(for: DropPayload.self) { model.handleDrop($0, into: item.path) }
        } else {
            // Rilasciare su un file equivale a rilasciare nella sua cartella, come nel Finder.
            TableRow(item)
                .itemProvider { model.dragProvider(for: item) }
                .dropDestination(for: DropPayload.self) {
                    model.handleDrop($0, into: item.isDirectory ? item.path : RemoteItem.parent(of: item.path))
                }
        }
    }
}

// MARK: - Vista a icone

struct FileIconView: View {
    @EnvironmentObject private var model: BrowserModel
    @FocusState private var focused: Bool
    /// Cartella su cui si sta trascinando, evidenziata.
    @State private var dropTarget: RemoteItem.ID?

    private let columns = [GridItem(.adaptive(minimum: 96, maximum: 112), spacing: 8, alignment: .top)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(model.displayedItems) { item in
                    IconCell(item: item, selected: model.selection.contains(item.id),
                             dropTarget: dropTarget == item.id)
                        .onTapGesture(count: 2) { model.open(item) }
                        .simultaneousGesture(TapGesture().onEnded { select(item) })
                        .contextMenu {
                            ItemContextMenu(ids: model.selection.contains(item.id) ? model.selection : [item.id])
                        }
                        .onDrag { model.dragProvider(for: item) ?? NSItemProvider() }
                        .dropDestination(for: DropPayload.self) { payloads, _ in
                            model.handleDrop(payloads, into: item.isDirectory ? item.path : model.currentPath)
                        } isTargeted: { targeted in
                            if targeted { dropTarget = item.isDirectory ? item.id : nil }
                            else if dropTarget == item.id { dropTarget = nil }
                        }
                }
            }
            .padding(16)
        }
        .background {
            Color(nsColor: .textBackgroundColor)
                .contentShape(Rectangle())
                .onTapGesture {
                    model.selection = []
                    focused = true
                }
        }
        .contextMenu { ItemContextMenu(ids: []) }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.space) {
            model.quickLookSelection()
            return .handled
        }
        .onKeyPress(.return) {
            model.openSelection()
            return .handled
        }
    }

    private func select(_ item: RemoteItem) {
        focused = true
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if model.selection.contains(item.id) {
                model.selection.remove(item.id)
            } else {
                model.selection.insert(item.id)
            }
        } else if flags.contains(.shift), let anchor = model.selection.first {
            let list = model.displayedItems
            if let a = list.firstIndex(where: { $0.id == anchor }),
               let b = list.firstIndex(where: { $0.id == item.id }) {
                let range = min(a, b)...max(a, b)
                model.selection = Set(list[range].map(\.id))
            }
        } else {
            model.selection = [item.id]
        }
    }
}

private struct IconCell: View {
    let item: RemoteItem
    let selected: Bool
    var dropTarget = false

    var body: some View {
        VStack(spacing: 4) {
            FileIcon(item: item, size: 64)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(dropTarget ? Color.accentColor.opacity(0.3)
                                         : (selected ? Color.secondary.opacity(0.22) : .clear))
                )
            Text(item.name)
                .font(.system(size: 12))
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .foregroundStyle(selected ? Color.white : (item.isHidden ? Color.secondary : Color.primary))
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(selected ? Color.accentColor : .clear)
                )
        }
        .frame(width: 100)
        .contentShape(Rectangle())
        .help(item.name)
    }
}

// MARK: - Menu contestuale

struct ItemContextMenu: View {
    let ids: Set<RemoteItem.ID>
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        if ids.isEmpty {
            Button("Nuova cartella") { model.beginNewFolder() }
            Button("Carica file…") { model.chooseFilesToUpload() }
            Divider()
            Button("Ottieni informazioni") { model.showInspector = true }
            Button("Copia percorso") { model.copyPathOfSelection() }
            Button("Apri nel Terminale") { model.openTerminal() }
            Divider()
            Toggle("Mostra file nascosti", isOn: $model.showHidden)
            Button("Aggiorna") { model.refresh() }
        } else {
            let single = ids.count == 1 ? ids.first.flatMap(model.item(withID:)) : nil
            Button("Apri") { model.open(ids: ids) }
            if single?.isDirectory == false {
                Button("Anteprima rapida") {
                    model.selection = ids
                    model.quickLookSelection()
                }
            }
            Divider()
            Button("Scarica") {
                model.selection = ids
                model.downloadSelection()
            }
            Button("Scarica in…") {
                model.selection = ids
                model.downloadSelectionChoosingFolder()
            }
            Divider()
            if let single {
                Button("Rinomina…") { model.activeSheet = .rename(single) }
            }
            Button("Elimina…", role: .destructive) {
                model.selection = ids
                model.beginDelete()
            }
            Divider()
            Button("Ottieni informazioni") {
                model.selection = ids
                model.showInspector = true
            }
            Button("Copia percorso") {
                model.selection = ids
                model.copyPathOfSelection()
            }
            if let single, single.isDirectory {
                Button("Apri nel Terminale") { model.openTerminal(at: single.path) }
                Button(model.isBookmarked(single.path) ? LocalizedStringKey("Rimuovi dai preferiti")
                                                       : LocalizedStringKey("Aggiungi ai preferiti")) {
                    model.selection = ids
                    model.toggleBookmarkForCurrentFolder()
                }
            }
        }
    }
}

// MARK: - Barra del percorso e di stato

struct PathBarView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                if let profile = model.profile {
                    Label(profile.displayName, systemImage: "server.rack")
                        .labelStyle(PathLabelStyle())
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                let components = model.pathComponents
                ForEach(Array(components.enumerated()), id: \.element.path) { index, component in
                    Button {
                        model.navigate(to: component.path)
                    } label: {
                        Label(component.path == "/" ? "/" : component.name,
                              systemImage: component.path == "/" ? "externaldrive" : "folder.fill")
                            .labelStyle(PathLabelStyle())
                    }
                    .buttonStyle(.plain)
                    .help(component.path)
                    if index < components.count - 1 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 24)
    }
}

private struct PathLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
                .font(.system(size: 10))
                .foregroundStyle(Color.accentColor)
            configuration.title
                .font(.system(size: 11))
                .lineLimit(1)
        }
        .padding(.horizontal, 3)
        .contentShape(Rectangle())
    }
}

struct StatusBarView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        let total = model.viewMode == .list ? model.visibleRows.count : model.displayedItems.count
        let selected = model.selection.count
        HStack {
            Spacer()
            if selected > 0 {
                Text("\(selected) di \(total) selezionati")
            } else if total == 1 {
                Text("1 elemento")
            } else {
                Text("\(total) elementi")
            }
            Spacer()
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .frame(height: 22)
        .background(.bar)
    }
}

// MARK: - Schermata iniziale

struct WelcomeView: View {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var store: ConnectionStore
    @ObservedObject private var screenSharing = ScreenSharing.shared

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 180), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "server.rack")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 50)
                Text("Connettiti a un server")
                    .font(.title2.weight(.semibold))
                Text("Sfoglia i file di un computer remoto tramite SSH / SFTP,\ncome faresti con il Finder.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                if !store.profiles.isEmpty {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(store.profiles) { profile in
                            Button {
                                model.connect(profile)
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: "server.rack")
                                        .font(.system(size: 26))
                                    Text(profile.displayName)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text(profile.endpointDescription)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.6)))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .overlay(alignment: .topTrailing) {
                                HStack(spacing: 0) {
                                    if screenSharing.isAvailable(profile.trimmedHost) {
                                        ScreenSharingButton(host: profile.trimmedHost, user: profile.trimmedUser,
                                                            size: 13, padding: 8)
                                    }
                                    Button {
                                        model.openTerminal(for: profile)
                                    } label: {
                                        Image(systemName: "apple.terminal")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.secondary)
                                            .padding(8)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Apri nel Terminale")
                                }
                            }
                            .task(id: profile.trimmedHost) { screenSharing.check(profile.trimmedHost) }
                            .contextMenu {
                                Button("Connetti") { model.connect(profile) }
                                Button("Apri nel Terminale") { model.openTerminal(for: profile) }
                                if screenSharing.isAvailable(profile.trimmedHost) {
                                    Button("Apri in Condivisione schermo") {
                                        screenSharing.open(host: profile.trimmedHost, user: profile.trimmedUser)
                                    }
                                }
                                Divider()
                                Button("Modifica…") { model.activeSheet = .editConnection(profile.id) }
                            }
                            .help(String(localized: "\(profile.endpointDescription) – clic per connetterti; clic destro per aprirla nel Terminale"))
                        }
                    }
                    .frame(maxWidth: 560)
                    .padding(.top, 6)
                }

                HStack {
                    Button("Nuova connessione…") { model.activeSheet = .connections(createNew: true) }
                        .buttonStyle(.borderedProminent)
                    Button("Gestisci connessioni…") { model.activeSheet = .connections(createNew: false) }
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }
}

// MARK: - Icone e formattazione

struct FileIcon: View {
    let item: RemoteItem
    let size: CGFloat

    var body: some View {
        Image(nsImage: IconProvider.icon(for: item))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .overlay(alignment: .bottomLeading) {
                if item.isSymlink {
                    Image(systemName: "arrow.up.forward.square.fill")
                        .font(.system(size: max(7, size * 0.28)))
                        .foregroundStyle(.white, .black.opacity(0.65))
                }
            }
    }
}

@MainActor
enum IconProvider {
    private static var cache: [String: NSImage] = [:]

    static func icon(for item: RemoteItem) -> NSImage {
        let type = item.contentType
        let key = type.identifier
        if let cached = cache[key] { return cached }
        let image = NSWorkspace.shared.icon(for: type)
        cache[key] = image
        return image
    }
}

enum Formatters {
    static func date(_ date: Date?) -> String {
        guard let date else { return "--" }
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return String(localized: "Oggi, \(time)") }
        if calendar.isDateInYesterday(date) { return String(localized: "Ieri, \(time)") }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    static func fullDate(_ date: Date?) -> String {
        guard let date else { return "--" }
        return date.formatted(date: .complete, time: .standard)
    }
}
