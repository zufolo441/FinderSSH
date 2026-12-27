import SwiftUI

@main
struct FinderSSHApp: App {
    @StateObject private var store = ConnectionStore.shared

    init() {
        // Avviata da `ssh` nel Terminale per una password: risponde ed esce senza aprire finestre.
        TerminalAskPass.runIfNeeded()
        ConnectionLog.bootstrapLibraryLogging()
    }

    var body: some Scene {
        WindowGroup("Finder SSH", id: "browser") {
            BrowserWindow()
                .environmentObject(store)
        }
        .defaultSize(width: 1000, height: 620)
        .windowToolbarStyle(.unified)
        .commands {
            BrowserCommands()
        }

        Window("Registro connessioni", id: ConnectionLogWindow.id) {
            ConnectionLogView()
        }
        .defaultSize(width: 860, height: 420)
    }
}

enum ConnectionLogWindow {
    static let id = "connection-log"
}

/// Voci dei menu (Archivio, Vista, Vai, Server) collegate alla finestra attiva.
struct BrowserCommands: Commands {
    @FocusedObject private var model: BrowserModel?
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var services = RemoteServices.shared

    private var connected: Bool { model?.isConnected ?? false }
    private var hasSelection: Bool { !(model?.selection.isEmpty ?? true) }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Informazioni su Finder SSH") { model?.activeSheet = .about }
                .disabled(model == nil)
        }

        CommandGroup(replacing: .help) {
            Button("Guida di Finder SSH") { NSWorkspace.shared.open(AppInfo.guideURL) }
                .keyboardShortcut("?", modifiers: .command)
            Divider()
            Button("Offrimi un caffè") { NSWorkspace.shared.open(AppInfo.coffeeURL) }
        }

        CommandGroup(after: .newItem) {
            Button("Nuova cartella") { model?.beginNewFolder() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!connected)
            Divider()
            Button("Apri") { model?.openSelection() }
                .keyboardShortcut(.downArrow, modifiers: .command)
                .disabled(!hasSelection)
            Button("Anteprima rapida") { model?.quickLookSelection() }
                .keyboardShortcut("y", modifiers: .command)
                .disabled(!hasSelection)
            Button("Ottieni informazioni") { model?.showInspector.toggle() }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(model == nil)
            Divider()
            Button("Scarica") { model?.downloadSelection() }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(!hasSelection)
            Button("Scarica in…") { model?.downloadSelectionChoosingFolder() }
                .disabled(!hasSelection)
            Button("Carica file…") { model?.chooseFilesToUpload() }
                .keyboardShortcut("u", modifiers: .command)
                .disabled(!connected)
            Divider()
            Button("Rinomina…") { model?.beginRename() }
                .disabled(model?.selection.count != 1)
            Button("Elimina") { model?.beginDelete() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!hasSelection)
        }

        CommandGroup(after: .pasteboard) {
            Button("Copia percorso") { model?.copyPathOfSelection() }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(!connected)
        }

        CommandGroup(before: .toolbar) {
            Button("Come icone") { model?.viewMode = .icons }
                .keyboardShortcut("1", modifiers: .command)
            Button("Come elenco") { model?.viewMode = .list }
                .keyboardShortcut("2", modifiers: .command)
            Divider()
            Button(model?.showHidden == true ? LocalizedStringKey("Nascondi file nascosti")
                                              : LocalizedStringKey("Mostra file nascosti")) {
                model?.showHidden.toggle()
            }
            .keyboardShortcut(".", modifiers: [.command, .shift])
            Button("Aggiorna") { model?.refresh() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!connected)
            Divider()
        }

        CommandMenu("Vai") {
            Button("Indietro") { model?.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!(model?.canGoBack ?? false))
            Button("Avanti") { model?.goForward() }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!(model?.canGoForward ?? false))
            Button("Cartella superiore") { model?.goUp() }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(!connected)
            Divider()
            Button("Inizio") { model?.goHome() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(!connected)
            Button("Radice") { model?.navigate(to: "/") }
                .disabled(!connected)
            Divider()
            Button("Vai alla cartella…") { model?.activeSheet = .goToFolder }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(!connected)
        }

        CommandMenu("Server") {
            Button("Connessioni…") { model?.activeSheet = .connections(createNew: false) }
                .keyboardShortcut("k", modifiers: .command)
            Button("Nuova connessione…") { model?.activeSheet = .connections(createNew: true) }
                .keyboardShortcut("k", modifiers: [.command, .shift])
            Divider()
            Button("Apri shell SSH nel Terminale") { model?.openInTerminal() }
                .keyboardShortcut("t", modifiers: [.command, .option])
                .disabled(model?.profile == nil)
            Button("Apri in Condivisione schermo") {
                if let profile = model?.profile { services.openScreenSharing(host: profile.trimmedHost, user: profile.trimmedUser) }
            }
            .disabled(!(model?.profile.map { services.isAvailable(.screenSharing, on: $0.trimmedHost) } ?? false))
            Button("Apri condivisione SMB nel Finder") {
                if let profile = model?.profile { services.openSMB(host: profile.trimmedHost, user: profile.trimmedUser) }
            }
            .disabled(!(model?.profile.map { services.isAvailable(.smb, on: $0.trimmedHost) } ?? false))
            Button("Disconnetti") { model?.disconnect() }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(model?.connectionState == .disconnected || model == nil)
            Divider()
            Button("Registro connessioni") { openWindow(id: ConnectionLogWindow.id) }
                .keyboardShortcut("l", modifiers: [.command, .option])
        }
    }
}
