import AppKit
import Foundation

/// Sa quali server hanno attiva la Condivisione schermo di macOS (porta 5900) e la apre.
@MainActor
final class ScreenSharing: ObservableObject {
    static let shared = ScreenSharing()

    /// Host (in minuscolo) su cui la Condivisione schermo risponde.
    @Published private(set) var availableHosts: Set<String> = []
    private var checkedAt: [String: Date] = [:]
    private var inFlight: Set<String> = []

    /// Dopo quanto tempo un controllo va ripetuto.
    private static let validity: TimeInterval = 120

    func isAvailable(_ host: String) -> Bool {
        availableHosts.contains(Self.key(host))
    }

    /// Controlla l'host, se non è stato fatto da poco. Un solo tentativo di connessione alla porta 5900.
    func check(_ host: String, force: Bool = false) {
        let key = Self.key(host)
        guard !key.isEmpty, !inFlight.contains(key) else { return }
        if !force, let date = checkedAt[key], Date().timeIntervalSince(date) < Self.validity { return }
        inFlight.insert(key)
        Task {
            let ok = await Probe.screenSharing(host: key)
            inFlight.remove(key)
            checkedAt[key] = Date()
            if ok { availableHosts.insert(key) } else { availableHosts.remove(key) }
        }
    }

    /// Apre l'app Condivisione schermo collegata all'host, con il nome utente già inserito.
    func open(host: String, user: String?) {
        var components = URLComponents()
        components.scheme = "vnc"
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
