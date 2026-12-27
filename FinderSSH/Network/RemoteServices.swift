import AppKit
import Foundation

/// Sa quali altri servizi offrono i server (Condivisione schermo di macOS, condivisione file SMB) e li apre.
@MainActor
final class RemoteServices: ObservableObject {
    static let shared = RemoteServices()

    enum Service: Hashable {
        /// Condivisione schermo di macOS o un altro server VNC (porta 5900).
        case screenSharing
        /// Condivisione file SMB (porta 445).
        case smb
    }

    /// Servizi trovati per host (in minuscolo).
    @Published private(set) var available: [String: Set<Service>] = [:]
    private var checkedAt: [String: Date] = [:]
    private var inFlight: Set<String> = []

    /// Dopo quanto tempo un controllo va ripetuto.
    private static let validity: TimeInterval = 120

    func isAvailable(_ service: Service, on host: String) -> Bool {
        available[Self.key(host)]?.contains(service) ?? false
    }

    /// Controlla i servizi dell'host, se non è stato fatto da poco: un tentativo di connessione per porta.
    func check(_ host: String, force: Bool = false) {
        let key = Self.key(host)
        guard !key.isEmpty, !inFlight.contains(key) else { return }
        if !force, let date = checkedAt[key], Date().timeIntervalSince(date) < Self.validity { return }
        inFlight.insert(key)
        Task {
            async let screen = Probe.screenSharing(host: key)
            async let smb = Probe.isOpen(host: key, port: 445)
            var found = Set<Service>()
            if await screen { found.insert(.screenSharing) }
            if await smb { found.insert(.smb) }
            inFlight.remove(key)
            checkedAt[key] = Date()
            available[key] = found
        }
    }

    /// Apre l'app Condivisione schermo collegata all'host, con il nome utente già inserito.
    func openScreenSharing(host: String, user: String?) {
        open(scheme: "vnc", host: host, user: user)
    }

    /// Apre la condivisione file SMB dell'host nel Finder, con il nome utente già inserito.
    func openSMB(host: String, user: String?) {
        open(scheme: "smb", host: host, user: user)
    }

    private func open(scheme: String, host: String, user: String?) {
        var components = URLComponents()
        components.scheme = scheme
        let trimmed = host.trimmingCharacters(in: .whitespaces)
        if trimmed.contains(":") {
            components.percentEncodedHost = "[\(trimmed)]" // IPv6
        } else {
            components.host = trimmed
        }
        if let user, !user.isEmpty { components.user = user }
        guard let url = components.url else { return }
        NSWorkspace.shared.open(url)
    }

    private static func key(_ host: String) -> String {
        host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
