import SwiftUI

/// Barra strumenti in stile Finder, con il pulsante "Connessioni" per gestire i server SSH/SFTP.
struct BrowserToolbar: ToolbarContent {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var store: ConnectionStore

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            ControlGroup {
                Button {
                    model.goBack()
                } label: {
                    Label("Indietro", systemImage: "chevron.left")
                }
                .help("Mostra la posizione precedente")
                .disabled(!model.canGoBack)

                Button {
                    model.goForward()
                } label: {
                    Label("Avanti", systemImage: "chevron.right")
                }
                .help("Mostra la posizione successiva")
                .disabled(!model.canGoForward)
            }
            .controlGroupStyle(.navigation)
        }

        ToolbarItem(placement: .primaryAction) {
            Picker("Vista", selection: $model.viewMode) {
                Label("Icone", systemImage: "square.grid.2x2").tag(BrowserModel.ViewMode.icons)
                Label("Elenco", systemImage: "list.bullet").tag(BrowserModel.ViewMode.list)
            }
            .pickerStyle(.segmented)
            .labelStyle(.iconOnly)
            .help("Cambia la modalità di visualizzazione")
        }

        ToolbarItem(placement: .primaryAction) {
            Menu {
                ActionMenuItems()
            } label: {
                Label("Azioni", systemImage: "ellipsis.circle")
            }
            .menuIndicator(.hidden)
            .help("Azioni sugli elementi selezionati")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.chooseFilesToUpload()
            } label: {
                Label("Carica", systemImage: "square.and.arrow.up")
            }
            .help("Carica file o cartelle dal Mac")
            .disabled(!model.isConnected)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.downloadSelection()
            } label: {
                Label("Scarica", systemImage: "square.and.arrow.down")
            }
            .help("Scarica la selezione nella cartella Download")
            .disabled(model.selection.isEmpty)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.showTransfers.toggle()
            } label: {
                Label("Trasferimenti", systemImage: model.hasRunningTransfers
                      ? "arrow.up.arrow.down.circle.fill" : "arrow.up.arrow.down.circle")
            }
            .help("Mostra i trasferimenti")
            .popover(isPresented: $model.showTransfers, arrowEdge: .bottom) {
                TransfersView()
                    .environmentObject(model)
            }
        }

        ToolbarItem(placement: .primaryAction) {
            ConnectionsToolbarButton()
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.openTerminal()
            } label: {
                Label("Terminale", systemImage: "apple.terminal")
            }
            .help(model.isConnected
                  ? String(localized: "Apri un terminale SSH su \(model.profile?.displayName ?? "") in \(model.currentPath)")
                  : String(localized: "Apri un terminale SSH sul server nella cartella aperta"))
            .disabled(!model.isConnected)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.showInspector.toggle()
            } label: {
                Label("Informazioni", systemImage: "info.circle")
            }
            .help("Mostra o nascondi il pannello informazioni")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.activeSheet = .about
            } label: {
                Label("Informazioni su Finder SSH", systemImage: "info.bubble")
            }
            .help("Informazioni su Finder SSH: versione, autore, licenza")
        }
    }
}

/// Pulsante "Connessioni": clic = apre il gestore; freccia = menu rapido dei server salvati.
struct ConnectionsToolbarButton: View {
    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var store: ConnectionStore

    var body: some View {
        Menu {
            if store.profiles.isEmpty {
                Text("Nessuna connessione salvata")
            } else {
                Section("Connetti a") {
                    ForEach(store.profiles) { profile in
                        Button {
                            model.connect(profile)
                        } label: {
                            if model.profile?.id == profile.id {
                                Label(profile.displayName, systemImage: "checkmark")
                            } else {
                                Text(profile.displayName)
                            }
                        }
                    }
                }
            }
            Divider()
            Button("Nuova connessione…") { model.activeSheet = .connections(createNew: true) }
            Button("Gestisci connessioni…") { model.activeSheet = .connections(createNew: false) }
            if model.connectionState != .disconnected {
                Divider()
                Button("Apri shell SSH nel Terminale") { model.openInTerminal() }
                if model.isTemporaryConnection {
                    Button("Salva come connessione…") { model.saveTemporaryConnection() }
                }
                Button("Disconnetti") { model.disconnect() }
            }
        } label: {
            Label("Connessioni", systemImage: model.isConnected ? "network.badge.shield.half.filled" : "network")
        } primaryAction: {
            model.activeSheet = .connections(createNew: false)
        }
        .help("Gestisci le connessioni SSH / SFTP")
    }
}

/// Voci del menu Azioni (usate anche nei menu contestuali).
struct ActionMenuItems: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        let hasSelection = !model.selection.isEmpty
        Group {
            Button("Nuova cartella") { model.beginNewFolder() }
                .disabled(!model.isConnected)
            Button("Carica file…") { model.chooseFilesToUpload() }
                .disabled(!model.isConnected)
            Divider()
            Button("Apri") { model.openSelection() }
                .disabled(!hasSelection)
            Button("Anteprima rapida") { model.quickLookSelection() }
                .disabled(!hasSelection)
            Button("Scarica") { model.downloadSelection() }
                .disabled(!hasSelection)
            Button("Scarica in…") { model.downloadSelectionChoosingFolder() }
                .disabled(!hasSelection)
            Divider()
            Button("Rinomina…") { model.beginRename() }
                .disabled(model.selection.count != 1)
            Button("Elimina…", role: .destructive) { model.beginDelete() }
                .disabled(!hasSelection)
            Divider()
            Button("Ottieni informazioni") { model.showInspector = true }
            Button("Copia percorso") { model.copyPathOfSelection() }
                .disabled(!model.isConnected)
            Button(model.isBookmarked(model.currentPath) ? LocalizedStringKey("Rimuovi dai preferiti")
                                                         : LocalizedStringKey("Aggiungi ai preferiti")) {
                model.toggleBookmarkForCurrentFolder()
            }
            .disabled(!model.isConnected)
            Divider()
            Toggle("Mostra file nascosti", isOn: $model.showHidden)
            Button("Aggiorna") { model.refresh() }
                .disabled(!model.isConnected)
        }
    }
}
