import Foundation

/// Metodo di autenticazione SSH.
enum AuthMethod: String, Codable, CaseIterable, Identifiable {
    case password
    case privateKey

    var id: String { rawValue }

    var label: String {
        switch self {
        case .password: return String(localized: "Password")
        case .privateKey: return String(localized: "Chiave SSH")
        }
    }
}

/// Una connessione SSH/SFTP salvata. Le password non vengono mai salvate qui:
/// stanno nel Portachiavi di macOS (vedi `Keychain`).
struct ConnectionProfile: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = ""
    var host = ""
    var port = 22
    var username = NSUserName()
    var auth: AuthMethod = .password
    var privateKeyPath = "~/.ssh/id_ed25519"
    var initialPath = ""
    var bookmarks: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        host = try c.decodeIfPresent(String.self, forKey: .host) ?? ""
        port = try c.decodeIfPresent(Int.self, forKey: .port) ?? 22
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? NSUserName()
        auth = try c.decodeIfPresent(AuthMethod.self, forKey: .auth) ?? .password
        privateKeyPath = try c.decodeIfPresent(String.self, forKey: .privateKeyPath) ?? "~/.ssh/id_ed25519"
        initialPath = try c.decodeIfPresent(String.self, forKey: .initialPath) ?? ""
        bookmarks = try c.decodeIfPresent([String].self, forKey: .bookmarks) ?? []
    }

    var trimmedHost: String { host.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedUser: String { username.trimmingCharacters(in: .whitespacesAndNewlines) }

    var displayName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { return n }
        if trimmedHost.isEmpty { return String(localized: "Nuova connessione") }
        return trimmedHost
    }

    var endpointDescription: String {
        port == 22 ? "\(trimmedUser)@\(trimmedHost)" : "\(trimmedUser)@\(trimmedHost):\(port)"
    }

    var expandedKeyPath: String { (privateKeyPath as NSString).expandingTildeInPath }

    var passwordAccount: String { "\(id.uuidString).password" }
    var passphraseAccount: String { "\(id.uuidString).passphrase" }

    var isValid: Bool {
        !trimmedHost.isEmpty && !trimmedUser.isEmpty && (1...65535).contains(port)
    }

    /// URL ssh:// per aprire una shell nel Terminale.
    var sshURL: URL? {
        var c = URLComponents()
        c.scheme = "ssh"
        c.user = trimmedUser
        c.host = trimmedHost
        if port != 22 { c.port = port }
        return c.url
    }
}
