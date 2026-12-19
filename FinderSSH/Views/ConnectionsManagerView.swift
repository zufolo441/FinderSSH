import SwiftUI
import UniformTypeIdentifiers

/// Gestore delle connessioni SSH/SFTP: elenco a sinistra, modifica a destra.
struct ConnectionsManagerView: View {
    let createNew: Bool
    var selectID: UUID?

    @EnvironmentObject private var store: ConnectionStore
    @EnvironmentObject private var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: UUID?
    @State private var importMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 210)
                Divider()
                editor
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .frame(width: 720, height: 520)
        .onAppear {
            if createNew {
                selectedID = store.addNew().id
            } else if let selectID, store.profile(id: selectID) != nil {
                selectedID = selectID
            } else {
                selectedID = model.profile?.id ?? store.profiles.first?.id
            }
        }
        .onDisappear {
            store.removeEmptyProfiles()
        }
        .alert("Importazione da ~/.ssh/config",
               isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button("OK") { importMessage = nil }
        } message: {
            Text(importMessage ?? "")
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selectedID) {
                Section("Connessioni") {
                    ForEach(store.profiles) { profile in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(profile.displayName).lineLimit(1)
                            Text(profile.trimmedHost.isEmpty ? "—" : profile.endpointDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .tag(profile.id)
                    }
                }
            }
            .listStyle(.sidebar)

            Divider()
            HStack(spacing: 0) {
                Button {
                    selectedID = store.addNew().id
                } label: {
                    Image(systemName: "plus").frame(width: 26, height: 22)
                }
                .help("Nuova connessione")
                Divider().frame(height: 16)
                Button {
                    guard let id = selectedID else { return }
                    let index = store.profiles.firstIndex { $0.id == id } ?? 0
                    if model.profile?.id == id { model.disconnect() }
                    store.delete(id: id)
                    selectedID = store.profiles.isEmpty ? nil : store.profiles[min(index, store.profiles.count - 1)].id
                } label: {
                    Image(systemName: "minus").frame(width: 26, height: 22)
                }
                .help("Elimina la connessione selezionata")
                .disabled(selectedID == nil)
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(4)
        }
    }

    @ViewBuilder
    private var editor: some View {
        if let id = selectedID, let index = store.profiles.firstIndex(where: { $0.id == id }) {
            ConnectionEditor(profile: $store.profiles[index])
                .id(id)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "network")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(.secondary)
                Text("Nessuna connessione selezionata")
                    .foregroundStyle(.secondary)
                Button("Nuova connessione") { selectedID = store.addNew().id }
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("Importa da ~/.ssh/config") {
                let added = store.importSSHConfig()
                importMessage = added == 0
                    ? String(localized: "Nessun nuovo host trovato in ~/.ssh/config.")
                    : String(localized: "Aggiunte \(added) connessioni.")
                if selectedID == nil { selectedID = store.profiles.first?.id }
            }
            Spacer()
            Button("Chiudi") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Connetti") {
                guard let id = selectedID, let profile = store.profile(id: id) else { return }
                dismiss()
                model.connect(profile)
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!(selectedID.flatMap { store.profile(id: $0) }?.isValid ?? false))
        }
        .padding(12)
    }
}

/// Modulo di modifica di una singola connessione.
private struct ConnectionEditor: View {
    @Binding var profile: ConnectionProfile
    @State private var password = ""
    @State private var passphrase = ""
    @State private var knownFingerprint: String?
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                TextField("Nome", text: $profile.name, prompt: Text(profile.trimmedHost.isEmpty ? String(localized: "Il mio server") : profile.trimmedHost))
            }

            Section("Server") {
                TextField("Indirizzo", text: $profile.host, prompt: Text("esempio.it oppure 192.168.1.10"))
                TextField("Porta", value: $profile.port, format: .number.grouping(.never))
                TextField("Utente", text: $profile.username)
            }

            Section("Autenticazione") {
                Picker("Metodo", selection: $profile.auth) {
                    ForEach(AuthMethod.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                if profile.auth == .password {
                    SecureField("Password", text: $password, prompt: Text("Chiesta alla connessione"))
                    Text("La password viene salvata nel Portachiavi di macOS. Lasciala vuota per inserirla a ogni connessione.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    LabeledContent("Chiave privata") {
                        HStack {
                            TextField("Chiave privata", text: $profile.privateKeyPath)
                                .labelsHidden()
                            Button("Scegli…", action: chooseKey)
                        }
                    }
                    SecureField("Passphrase", text: $passphrase, prompt: Text("Nessuna"))
                    Text("Supportate chiavi Ed25519, ECDSA e RSA in formato OpenSSH. La passphrase viene salvata nel Portachiavi.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Opzioni") {
                TextField("Cartella iniziale", text: $profile.initialPath, prompt: Text("Cartella Inizio dell'utente"))
            }

            Section("Sicurezza") {
                if let knownFingerprint {
                    LabeledContent("Chiave del server") {
                        Text(knownFingerprint)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                    Button("Dimentica la chiave del server") {
                        KnownHostsStore.shared.forget(host: profile.trimmedHost, port: profile.port)
                        refreshFingerprint()
                    }
                } else {
                    Text("La chiave del server verrà mostrata alla prima connessione per conferma.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            password = Keychain.get(profile.passwordAccount) ?? ""
            passphrase = Keychain.get(profile.passphraseAccount) ?? ""
            refreshFingerprint()
            DispatchQueue.main.async { loaded = true }
        }
        .onChange(of: password) {
            if loaded { Keychain.set(password, for: profile.passwordAccount) }
        }
        .onChange(of: passphrase) {
            if loaded { Keychain.set(passphrase, for: profile.passphraseAccount) }
        }
        .onChange(of: profile.host) { refreshFingerprint() }
        .onChange(of: profile.port) { refreshFingerprint() }
    }

    private func refreshFingerprint() {
        knownFingerprint = KnownHostsStore.shared
            .lookup(host: profile.trimmedHost, port: profile.port)
            .map { "\(HostKeyInfo.keyType(ofOpenSSH: $0)) \(HostKeyInfo.fingerprint(ofOpenSSH: $0))" }
    }

    private func chooseKey() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.prompt = String(localized: "Scegli")
        panel.message = String(localized: "Scegli il file della chiave privata (es. ~/.ssh/id_ed25519)")
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh")
        if panel.runModal() == .OK, let url = panel.url {
            profile.privateKeyPath = (url.path as NSString).abbreviatingWithTildeInPath
        }
    }
}
