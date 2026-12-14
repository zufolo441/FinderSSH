import SwiftUI

/// Barra laterale: server salvati, posizioni e preferiti della connessione attiva.
struct SidebarView: View {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var store: ConnectionStore

    enum Item: Hashable {
        case server(UUID)
        case place(String)
    }

    private var selection: Binding<Item?> {
        Binding {
            guard let profile = model.profile, model.connectionState != .disconnected else { return nil }
            guard model.isConnected else { return .server(profile.id) }
            let path = model.currentPath
            if path == model.homePath || path == "/" || model.bookmarks.contains(path) {
                return .place(path)
            }
            return .server(profile.id)
        } set: { newValue in
            switch newValue {
            case .server(let id):
                if let profile = store.profile(id: id) { model.connect(profile) }
            case .place(let path):
                model.navigate(to: path)
            case nil:
                break
            }
        }
    }

    var body: some View {
        List(selection: selection) {
            if model.isConnected {
                Section("Posizioni") {
                    Label("Inizio", systemImage: "house")
                        .tag(Item.place(model.homePath))
                    if model.homePath != "/" {
                        Label("Radice", systemImage: "externaldrive")
                            .tag(Item.place("/"))
                    }
                }

                if !model.bookmarks.isEmpty {
                    Section("Preferiti") {
                        ForEach(model.bookmarks, id: \.self) { path in
                            Label((path as NSString).lastPathComponent, systemImage: "folder")
                                .help(path)
                                .tag(Item.place(path))
                                .contextMenu {
                                    Button("Rimuovi dai preferiti") {
                                        if let id = model.profile?.id {
                                            store.toggleBookmark(path, profileID: id)
                                        }
                                    }
                                }
                        }
                    }
                }
            }

            Section("Server") {
                if store.profiles.isEmpty {
                    Button {
                        model.activeSheet = .connections(createNew: true)
                    } label: {
                        Label("Aggiungi server…", systemImage: "plus.circle")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                ForEach(store.profiles) { profile in
                    ServerRow(profile: profile)
                        .tag(Item.server(profile.id))
                        .contextMenu {
                            Button("Connetti") { model.connect(profile) }
                            Button("Modifica…") { model.activeSheet = .connections(createNew: false) }
                            if model.profile?.id == profile.id {
                                Button("Disconnetti") { model.disconnect() }
                            }
                        }
                }
            }
        }
        .listStyle(.sidebar)
    }
}

private struct ServerRow: View {
    let profile: ConnectionProfile
    @EnvironmentObject private var model: BrowserModel

    private var isActive: Bool { model.profile?.id == profile.id }

    var body: some View {
        HStack(spacing: 4) {
            Label {
                Text(profile.displayName).lineLimit(1)
            } icon: {
                Image(systemName: "server.rack")
            }
            Spacer(minLength: 4)
            if isActive && model.connectionState == .connecting {
                ProgressView().controlSize(.mini)
            } else if isActive && model.isConnected {
                Button {
                    model.disconnect()
                } label: {
                    Image(systemName: "eject.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Disconnetti")
            }
        }
        .help(profile.endpointDescription)
    }
}
