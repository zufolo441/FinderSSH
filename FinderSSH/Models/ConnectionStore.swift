import Foundation

/// Elenco delle connessioni salvate (persistito in UserDefaults).
@MainActor
final class ConnectionStore: ObservableObject {
    static let shared = ConnectionStore()

    @Published var profiles: [ConnectionProfile] = [] {
        didSet { save() }
    }

    private let defaultsKey = "connections.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([ConnectionProfile].self, from: data) {
            profiles = decoded
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    func profile(id: UUID) -> ConnectionProfile? {
        profiles.first { $0.id == id }
    }

    @discardableResult
    func addNew() -> ConnectionProfile {
        let p = ConnectionProfile()
        profiles.append(p)
        return p
    }

    func delete(id: UUID) {
        guard let p = profile(id: id) else { return }
        Keychain.delete(p.passwordAccount)
        Keychain.delete(p.passphraseAccount)
        profiles.removeAll { $0.id == id }
    }

    /// Elimina le connessioni lasciate vuote nel gestore.
    func removeEmptyProfiles() {
        let empty = profiles.filter { $0.trimmedHost.isEmpty && $0.name.isEmpty }
        for p in empty { delete(id: p.id) }
    }

    func toggleBookmark(_ path: String, profileID: UUID) {
        guard let i = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        if let j = profiles[i].bookmarks.firstIndex(of: path) {
            profiles[i].bookmarks.remove(at: j)
        } else {
            profiles[i].bookmarks.append(path)
        }
    }

    /// Importa gli host da ~/.ssh/config. Restituisce quanti ne sono stati aggiunti.
    func importSSHConfig() -> Int {
        let imported = SSHConfigImporter.load()
        var added = 0
        for p in imported {
            let exists = profiles.contains {
                $0.trimmedHost.lowercased() == p.trimmedHost.lowercased()
                    && $0.trimmedUser == p.trimmedUser && $0.port == p.port
            }
            if !exists {
                profiles.append(p)
                added += 1
            }
        }
        return added
    }
}

/// Parser semplificato di ~/.ssh/config (Host, HostName, User, Port, IdentityFile).
enum SSHConfigImporter {
    static func load() -> [ConnectionProfile] {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".ssh/config")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }

        var result: [ConnectionProfile] = []
        var current: [ConnectionProfile] = []

        func flush() {
            result.append(contentsOf: current)
            current = []
        }

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" || $0 == "=" })
            guard parts.count == 2 else { continue }
            let key = parts[0].lowercased()
            var value = parts[1].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "=")))
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }

            switch key {
            case "host":
                flush()
                let aliases = value.split(separator: " ")
                    .map(String.init)
                    .filter { !$0.contains("*") && !$0.contains("?") && !$0.hasPrefix("!") }
                current = aliases.map { alias in
                    var p = ConnectionProfile()
                    p.name = alias
                    p.host = alias
                    p.auth = .password
                    return p
                }
            case "match":
                flush()
            case "hostname":
                for i in current.indices { current[i].host = value }
            case "user":
                for i in current.indices { current[i].username = value }
            case "port":
                if let port = Int(value) {
                    for i in current.indices { current[i].port = port }
                }
            case "identityfile":
                for i in current.indices where current[i].auth != .privateKey {
                    current[i].auth = .privateKey
                    current[i].privateKeyPath = value
                }
            default:
                break
            }
        }
        flush()

        // Se non è indicata una chiave ma ne esiste una predefinita, usala.
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let defaultKey = ["id_ed25519", "id_rsa"].first {
            FileManager.default.fileExists(atPath: "\(home)/.ssh/\($0)")
        }
        if let defaultKey {
            for i in result.indices where result[i].auth == .password {
                result[i].auth = .privateKey
                result[i].privateKeyPath = "~/.ssh/\(defaultKey)"
            }
        }
        return result
    }
}
