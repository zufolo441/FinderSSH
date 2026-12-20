import SwiftUI
import QuickLook

/// Finestra principale in stile Finder: barra laterale, contenuto, barra strumenti.
struct BrowserWindow: View {
    @StateObject private var model = BrowserModel()
    @EnvironmentObject private var store: ConnectionStore

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 320)
        } detail: {
            BrowserDetailView()
                .inspector(isPresented: $model.showInspector) {
                    InspectorView()
                        .inspectorColumnWidth(min: 240, ideal: 270, max: 360)
                }
        }
        .navigationTitle(model.windowTitle)
        .navigationSubtitle(model.windowSubtitle)
        .toolbar { BrowserToolbar() }
        .toolbarTitleMenu {
            if model.isConnected {
                ForEach(model.pathComponents.reversed(), id: \.path) { component in
                    Button {
                        model.navigate(to: component.path)
                    } label: {
                        Label(component.name, systemImage: component.path == "/" ? "externaldrive" : "folder")
                    }
                }
            }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Cerca in questa cartella")
        .environmentObject(model)
        .focusedSceneObject(model)
        .sheet(item: $model.activeSheet) { sheet in
            SheetContent(sheet: sheet)
                .environmentObject(model)
                .environmentObject(store)
        }
        .quickLookPreview($model.quickLookURL)
        .modifier(BrowserAlerts(model: model))
        .onChange(of: store.profiles) {
            model.profileDidChange()
        }
        .onDisappear {
            model.disconnect()
        }
    }
}

/// Contenuto dei fogli modali.
private struct SheetContent: View {
    let sheet: BrowserModel.ActiveSheet
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        switch sheet {
        case .connections(let createNew):
            ConnectionsManagerView(createNew: createNew)
        case .editConnection(let id):
            ConnectionsManagerView(createNew: false, selectID: id)
        case .quickConnect(let server):
            QuickConnectView(server: server)
        case .addSubnet:
            TextPromptView(
                title: "Cerca in un'altra subnet",
                message: "Indirizzo e maschera (es. 10.0.5.0/24) oppure un intervallo (es. 10.0.5.10-50). Al massimo 4096 indirizzi; la subnet viene ricordata.",
                initialText: "",
                confirmTitle: "Cerca"
            ) { text in
                if !NetworkScanner.shared.addSubnet(text) {
                    model.errorAlert = BrowserModel.ErrorAlert(
                        title: String(localized: "Subnet non valida"),
                        message: String(localized: "Scrivi ad esempio 10.0.5.0/24 o 10.0.5.10-50 (al massimo 4096 indirizzi)."))
                }
            }
        case .password(let prompt):
            PasswordPromptView(prompt: prompt)
        case .newFolder:
            TextPromptView(
                title: "Nuova cartella",
                message: "Crea una cartella in \(model.currentPath)",
                initialText: String(localized: "cartella senza titolo"),
                confirmTitle: "Crea"
            ) { model.createFolder(named: $0) }
        case .rename(let item):
            TextPromptView(
                title: "Rinomina",
                message: "Nuovo nome per “\(item.name)”",
                initialText: item.name,
                confirmTitle: "Rinomina"
            ) { model.rename(item, to: $0) }
        case .goToFolder:
            TextPromptView(
                title: "Vai alla cartella",
                message: "Inserisci un percorso (es. /var/log oppure ~/progetti)",
                initialText: model.currentPath,
                confirmTitle: "Vai"
            ) { model.navigate(to: $0) }
        case .about:
            AboutView()
        }
    }
}

/// Avvisi: errori, chiave host, conferma eliminazione, conflitti di upload.
private struct BrowserAlerts: ViewModifier {
    @ObservedObject var model: BrowserModel
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            .alert(
                model.errorAlert?.title ?? "",
                isPresented: Binding(get: { model.errorAlert != nil }, set: { if !$0 { model.errorAlert = nil } }),
                presenting: model.errorAlert
            ) { alert in
                if alert.showsLog {
                    Button("Mostra registro") {
                        model.errorAlert = nil
                        openWindow(id: ConnectionLogWindow.id)
                    }
                }
                Button("OK") { model.errorAlert = nil }
            } message: { alert in
                Text(alert.message)
            }
            .background {
                Color.clear
                    .alert(
                        hostKeyTitle,
                        isPresented: Binding(get: { model.hostKeyPrompt != nil }, set: { _ in }),
                        presenting: model.hostKeyPrompt
                    ) { prompt in
                        if case .changed = prompt.check {
                            Button("Annulla", role: .cancel) { model.resolveHostKey(false) }
                            Button("Accetta la nuova chiave", role: .destructive) { model.resolveHostKey(true) }
                        } else {
                            Button("Connetti") { model.resolveHostKey(true) }
                            Button("Annulla", role: .cancel) { model.resolveHostKey(false) }
                        }
                    } message: { prompt in
                        Text(hostKeyMessage(prompt))
                    }
            }
            .background {
                Color.clear
                    .alert(
                        deleteTitle,
                        isPresented: Binding(get: { !model.deleteCandidates.isEmpty },
                                             set: { if !$0 { model.deleteCandidates = [] } })
                    ) {
                        Button("Elimina", role: .destructive) { model.confirmDelete() }
                        Button("Annulla", role: .cancel) { model.deleteCandidates = [] }
                    } message: {
                        Text("Gli elementi verranno eliminati definitivamente dal server. Questa azione non può essere annullata.")
                    }
            }
            .background {
                Color.clear
                    .alert(
                        conflictTitle,
                        isPresented: Binding(get: { model.uploadConflict != nil }, set: { _ in })
                    ) {
                        Button("Sostituisci") { model.resolveUploadConflict(replace: true) }
                        Button("Salta esistenti") { model.resolveUploadConflict(replace: false) }
                        Button("Annulla", role: .cancel) { model.uploadConflict = nil }
                    } message: {
                        Text("Gli elementi esistenti verranno sovrascritti se scegli “Sostituisci”.")
                    }
            }
    }

    private var hostKeyTitle: String {
        guard let prompt = model.hostKeyPrompt else { return "" }
        if case .changed = prompt.check { return String(localized: "ATTENZIONE: la chiave del server è cambiata!") }
        return String(localized: "Server sconosciuto")
    }

    private func hostKeyMessage(_ prompt: BrowserModel.HostKeyPrompt) -> String {
        let info = prompt.info
        switch prompt.check {
        case .unknown:
            return String(localized: """
            Non è possibile verificare l'autenticità di \(info.endpoint).

            Impronta della chiave \(info.keyType):
            \(info.fingerprint)

            Vuoi considerarlo affidabile e connetterti?
            """)
        case .changed(let previous):
            return String(localized: """
            La chiave presentata da \(info.endpoint) è diversa da quella memorizzata. \
            Potrebbe trattarsi di un attacco (man-in-the-middle) oppure il server è stato reinstallato.

            Chiave memorizzata: \(previous)
            Nuova chiave \(info.keyType): \(info.fingerprint)
            """)
        }
    }

    private var deleteTitle: String {
        let c = model.deleteCandidates
        if c.count == 1 { return String(localized: "Vuoi eliminare “\(c[0].name)”?") }
        return String(localized: "Vuoi eliminare \(c.count) elementi?")
    }

    private var conflictTitle: String {
        guard let c = model.uploadConflict else { return "" }
        if c.conflicting.count == 1 { return String(localized: "Esiste già un elemento chiamato “\(c.conflicting[0])”.") }
        return String(localized: "\(c.conflicting.count) elementi esistono già in questa cartella.")
    }
}
