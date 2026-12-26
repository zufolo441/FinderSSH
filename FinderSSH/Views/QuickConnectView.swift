import SwiftUI

/// Foglio mostrato cliccando un server trovato in rete: chiede le credenziali per una
/// connessione estemporanea, oppure crea una connessione stabile.
struct QuickConnectView: View {
    let server: DiscoveredServer

    @EnvironmentObject private var model: BrowserModel
    @EnvironmentObject private var store: ConnectionStore
    @Environment(\.dismiss) private var dismiss

    @State private var username = NSUserName()
    @State private var auth: AuthMethod = .password
    @State private var password = ""
    @State private var keyPath = "~/.ssh/id_ed25519"
    @State private var passphrase = ""
    @FocusState private var passwordFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: server.isThisMac ? "desktopcomputer" : (server.isThunderbolt ? "bolt.fill" : "server.rack"))
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connetti a “\(server.displayName)”")
                        .font(.headline)
                    Text(details)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            Form {
                TextField("Utente", text: $username)
                Picker("Metodo", selection: $auth) {
                    ForEach(AuthMethod.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                if auth == .password {
                    SecureField("Password", text: $password, prompt: Text("Chiesta alla connessione"))
                        .focused($passwordFocused)
                } else {
                    LabeledContent("Chiave privata") {
                        HStack {
                            TextField("Chiave privata", text: $keyPath)
                                .labelsHidden()
                            Button("Scegli…", action: chooseKey)
                        }
                    }
                    SecureField("Passphrase", text: $passphrase, prompt: Text("Nessuna"))
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: auth == .password ? 150 : 185)

            Text("“Connetti” apre una connessione estemporanea, che non viene salvata. “Crea connessione…” la aggiunge alle connessioni salvate, con nome e opzioni.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Crea connessione…", action: createConnection)
                Spacer()
                Button("Annulla", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Connetti", action: connect)
                    .keyboardShortcut(.defaultAction)
                    .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear {
            if FileManager.default.fileExists(atPath: (keyPath as NSString).expandingTildeInPath) == false,
               let found = ["id_ed25519", "id_ecdsa", "id_rsa"].first(where: {
                   FileManager.default.fileExists(atPath: NSHomeDirectory() + "/.ssh/" + $0)
               }) {
                keyPath = "~/.ssh/" + found
            }
            passwordFocused = true
        }
    }

    private var details: String {
        var parts = [server.connectHost == server.address ? server.address : "\(server.connectHost) (\(server.address))"]
        if server.port != 22 { parts[0] += ":\(server.port)" }
        if let software = server.softwareDescription { parts.append(software) }
        if server.isThunderbolt { parts.append("Thunderbolt") }
        return parts.joined(separator: " · ")
    }

    private func makeProfile() -> ConnectionProfile {
        var profile = ConnectionProfile()
        profile.name = server.isThunderbolt ? "\(server.displayName) (Thunderbolt)" : server.displayName
        profile.host = server.connectHost
        profile.port = server.port
        profile.username = username.trimmingCharacters(in: .whitespaces)
        profile.auth = auth
        profile.privateKeyPath = keyPath
        return profile
    }

    private func connect() {
        let profile = makeProfile()
        dismiss()
        model.connectTemporary(profile,
                               password: auth == .password && !password.isEmpty ? password : nil,
                               passphrase: auth == .privateKey && !passphrase.isEmpty ? passphrase : nil)
    }

    private func createConnection() {
        let profile = makeProfile()
        if auth == .password, !password.isEmpty { Keychain.set(password, for: profile.passwordAccount) }
        if auth == .privateKey, !passphrase.isEmpty { Keychain.set(passphrase, for: profile.passphraseAccount) }
        store.profiles.append(profile)
        dismiss()
        // Il gestore si apre dopo la chiusura di questo foglio.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            model.activeSheet = .editConnection(profile.id)
        }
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
            keyPath = (url.path as NSString).abbreviatingWithTildeInPath
        }
    }
}
