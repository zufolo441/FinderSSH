import SwiftUI

/// Barra laterale: server salvati, posizioni e preferiti della connessione attiva.
struct SidebarView: View {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var store: ConnectionStore
    @ObservedObject private var scanner = NetworkScanner.shared

    enum Item: Hashable {
        case server(UUID)
        case place(String)
        case network(String)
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
            case .network(let id):
                guard let server = scanner.servers.first(where: { $0.id == id }) else { return }
                if let saved = savedProfile(for: server) {
                    model.connect(saved)
                } else {
                    model.activeSheet = .quickConnect(server)
                }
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
                if model.isTemporaryConnection, let profile = model.profile {
                    ServerRow(profile: profile, temporary: true)
                        .tag(Item.server(profile.id))
                        .contextMenu {
                            Button("Salva come connessione…") { model.saveTemporaryConnection() }
                            Button("Apri nel Terminale") { model.openTerminal() }
                            screenSharingMenuItem(host: profile.trimmedHost, user: profile.trimmedUser)
                            Button("Disconnetti") { model.disconnect() }
                        }
                }
                ForEach(store.profiles) { profile in
                    ServerRow(profile: profile)
                        .tag(Item.server(profile.id))
                        .contextMenu {
                            Button("Connetti") { model.connect(profile) }
                            Button("Apri nel Terminale") { model.openTerminal(for: profile) }
                            screenSharingMenuItem(host: profile.trimmedHost, user: profile.trimmedUser)
                            Button("Modifica…") { model.activeSheet = .editConnection(profile.id) }
                            if model.profile?.id == profile.id {
                                Button("Disconnetti") { model.disconnect() }
                            }
                        }
                }
            }

            Section {
                ForEach(scanner.servers) { server in
                    NetworkServerRow(server: server, saved: savedProfile(for: server) != nil)
                        .tag(Item.network(server.id))
                        .contextMenu {
                            if let saved = savedProfile(for: server) {
                                Button("Connetti") { model.connect(saved) }
                            } else {
                                Button("Connetti…") { model.activeSheet = .quickConnect(server) }
                            }
                            screenSharingMenuItem(host: server.connectHost, user: nil)
                            Button("Copia indirizzo") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(server.address, forType: .string)
                            }
                        }
                }
                if scanner.servers.isEmpty {
                    Text(scanner.isScanning ? LocalizedStringKey("Ricerca in corso…") : LocalizedStringKey("Nessun server trovato"))
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                }
            } header: {
                NetworkSectionHeader()
            }
        }
        .listStyle(.sidebar)
        .onAppear { scanner.startIfNeeded() }
    }

    @ViewBuilder
    private func screenSharingMenuItem(host: String, user: String?) -> some View {
        if RemoteServices.shared.isAvailable(.screenSharing, on: host) {
            Button("Apri in Condivisione schermo") { RemoteServices.shared.openScreenSharing(host: host, user: user) }
        }
        if RemoteServices.shared.isAvailable(.smb, on: host) {
            Button("Apri condivisione SMB nel Finder") { RemoteServices.shared.openSMB(host: host, user: user) }
        }
    }

    /// Connessione salvata che punta allo stesso server (per nome o indirizzo e porta).
    private func savedProfile(for server: DiscoveredServer) -> ConnectionProfile? {
        // Via Thunderbolt conta solo l'indirizzo: una connessione salvata per nome passerebbe da un'altra rete.
        let names = Set((server.isThunderbolt ? [server.address] : [server.address, server.connectHost, server.displayName])
            .map { $0.lowercased() })
        return store.profiles.first { names.contains($0.trimmedHost.lowercased()) && $0.port == server.port }
    }
}

/// Intestazione della sezione "Rete": avanzamento della ricerca e menu delle subnet.
private struct NetworkSectionHeader: View {
    @EnvironmentObject private var model: BrowserModel
    @ObservedObject private var scanner = NetworkScanner.shared

    var body: some View {
        HStack(spacing: 4) {
            Text("Rete")
            Spacer()
            if scanner.isScanning {
                ProgressView().controlSize(.mini)
            }
            Menu {
                Button("Cerca di nuovo") { scanner.rescan() }
                Button("Cerca in un'altra subnet…") { model.activeSheet = .addSubnet }
                let locals = scanner.localSubnetDescriptions
                if !locals.isEmpty {
                    Section("Reti di questo Mac") {
                        ForEach(locals, id: \.self) { Text($0) }
                    }
                }
                if !scanner.extraSubnets.isEmpty {
                    Section("Altre subnet (clic per rimuovere)") {
                        ForEach(scanner.extraSubnets, id: \.self) { subnet in
                            Button(subnet) { scanner.removeSubnet(subnet) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Cerca server SSH nella rete")
        }
    }
}

/// Server SSH trovato in rete.
private struct NetworkServerRow: View {
    let server: DiscoveredServer
    let saved: Bool
    @ObservedObject private var services = RemoteServices.shared

    var body: some View {
        HStack(spacing: 4) {
            label
            Spacer(minLength: 4)
            if !server.isThisMac && services.isAvailable(.screenSharing, on: server.connectHost) {
                ScreenSharingButton(host: server.connectHost, user: nil, size: 11)
            }
        }
        .help(help)
        .task(id: server.connectHost) { if !server.isThisMac { services.check(server.connectHost) } }
    }

    private var label: some View {
        Label {
            VStack(alignment: .leading, spacing: 0) {
                Text(server.displayName).lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } icon: {
            Image(systemName: server.isThisMac ? "desktopcomputer"
                  : server.isThunderbolt ? "bolt.fill" : (saved ? "server.rack" : "network"))
        }
    }

    private var subtitle: String {
        var s = server.displayName == server.address ? (server.softwareDescription ?? server.address) : server.address
        if server.isThisMac { s += " · " + String(localized: "questo Mac") }
        if server.isThunderbolt { s = "Thunderbolt · " + s }
        return s
    }

    private var help: String {
        var lines = [server.connectHost == server.address ? server.address : "\(server.connectHost) – \(server.address)"]
        if let banner = server.banner { lines.append(banner) }
        if server.isThunderbolt { lines.append(String(localized: "Collegato con un cavo Thunderbolt: i file passano sul cavo")) }
        lines.append(saved ? String(localized: "Connessione salvata: clic per connetterti")
                           : String(localized: "Clic per connetterti o creare una connessione"))
        return lines.joined(separator: "\n")
    }
}

private struct ServerRow: View {
    let profile: ConnectionProfile
    var temporary = false
    @EnvironmentObject private var model: BrowserModel
    @ObservedObject private var services = RemoteServices.shared

    private var isActive: Bool { model.profile?.id == profile.id }

    var body: some View {
        HStack(spacing: 4) {
            Label {
                Text(profile.displayName).lineLimit(1)
            } icon: {
                Image(systemName: temporary ? "bolt.horizontal" : "server.rack")
            }
            Spacer(minLength: 4)
            if services.isAvailable(.screenSharing, on: profile.trimmedHost) {
                ScreenSharingButton(host: profile.trimmedHost, user: profile.trimmedUser, size: 11)
            }
            Button {
                // Sul server connesso il Terminale si apre nella cartella che stai guardando.
                if isActive && model.isConnected { model.openTerminal() } else { model.openTerminal(for: profile) }
            } label: {
                Image(systemName: "apple.terminal")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Apri nel Terminale")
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
        .help(temporary ? String(localized: "\(profile.endpointDescription) – connessione estemporanea, non salvata")
                        : profile.endpointDescription)
        .task(id: profile.trimmedHost) { services.check(profile.trimmedHost) }
    }
}

/// Pulsante che apre l'app Condivisione schermo collegata all'host.
struct ScreenSharingButton: View {
    let host: String
    let user: String?
    var size: CGFloat = 11
    var padding: CGFloat = 0

    var body: some View {
        Button {
            RemoteServices.shared.openScreenSharing(host: host, user: user)
        } label: {
            Image(systemName: "display")
                .font(.system(size: size))
                .foregroundStyle(.secondary)
                .padding(padding)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Apri in Condivisione schermo")
    }
}
