import Foundation
import Darwin

/// Fornisce a `ssh`, nel Terminale, la password o la passphrase salvate nel Portachiavi.
///
/// Lo script del terminale indica Finder SSH come `SSH_ASKPASS`: quando `ssh` deve chiedere
/// qualcosa avvia Finder SSH con la domanda come argomento. Se la domanda è una password o una
/// passphrase e il codice monouso ricevuto è valido, la risposta viene presa dal Portachiavi;
/// in ogni altro caso (codice scaduto, password rifiutata, codici di verifica, conferme)
/// la domanda viene posta nel Terminale come farebbe `ssh`.
///
/// Il codice monouso vale per una sola risposta e scade dopo due minuti: senza un codice valido
/// Finder SSH non consegna nessuna password a chi lo avvia.
enum TerminalAskPass {
    static let tokenVariable = "FSSH_ASKPASS_TOKEN"
    private static let lifetime: TimeInterval = 120

    private struct Entry: Codable {
        let account: String
        let expires: Date
    }

    private static var tokensURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FinderSSH", isDirectory: true)
            .appendingPathComponent("askpass-tokens.json")
    }

    // MARK: - Lato app

    /// Crea un codice monouso per il segreto salvato con `account` nel Portachiavi.
    static func issueToken(for account: String) -> String? {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        var entries = load().filter { $0.value.expires > Date() }
        entries[token] = Entry(account: account, expires: Date().addingTimeInterval(lifetime))
        return save(entries) ? token : nil
    }

    private static func load() -> [String: Entry] {
        guard let data = try? Data(contentsOf: tokensURL),
              let entries = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return entries
    }

    @discardableResult
    private static func save(_ entries: [String: Entry]) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(at: tokensURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(entries) else { return false }
        // Il file è leggibile solo dall'utente.
        if !fm.fileExists(atPath: tokensURL.path) {
            fm.createFile(atPath: tokensURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        do {
            try data.write(to: tokensURL)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tokensURL.path)
            return true
        } catch {
            return false
        }
    }

    /// Usa (e cancella) un codice: restituisce l'account del Portachiavi se il codice è valido.
    private static func consume(_ token: String) -> String? {
        var entries = load()
        guard let entry = entries.removeValue(forKey: token) else { return nil }
        save(entries.filter { $0.value.expires > Date() })
        return entry.expires > Date() ? entry.account : nil
    }

    // MARK: - Lato ssh

    /// Se Finder SSH è stato avviato da `ssh` come programma per le password, risponde ed esce.
    static func runIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard let token = env[tokenVariable], env["SSH_ASKPASS_REQUIRE"] != nil else { return }
        let prompt = CommandLine.arguments.dropFirst().first ?? "Password:"
        let lower = prompt.lowercased()
        if lower.contains("password") || lower.contains("passphrase"),
           let account = consume(token), let secret = Keychain.get(account) {
            FileHandle.standardOutput.write(Data((secret + "\n").utf8))
            exit(0)
        }
        askInTerminal(prompt)
    }

    /// Pone la domanda nel Terminale (senza eco per password e codici, con eco per le conferme).
    private static func askInTerminal(_ prompt: String) -> Never {
        let confirmation = prompt.contains("(yes/no")
        var buffer = [CChar](repeating: 0, count: 1024)
        let flags = confirmation ? RPP_ECHO_ON | RPP_REQUIRE_TTY : RPP_ECHO_OFF | RPP_REQUIRE_TTY
        let text = prompt.hasSuffix(" ") ? prompt : prompt + " "
        guard let answer = readpassphrase(text, &buffer, buffer.count, flags) else { exit(1) }
        FileHandle.standardOutput.write(Data((String(cString: answer) + "\n").utf8))
        exit(0)
    }
}
