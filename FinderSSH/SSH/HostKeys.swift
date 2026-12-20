import Foundation
import CryptoKit
import NIOCore
import NIOSSH

/// Informazioni sulla chiave pubblica presentata dal server.
struct HostKeyInfo: Sendable {
    let host: String
    let port: Int
    let keyType: String
    let fingerprint: String
    let openSSH: String

    var endpoint: String { port == 22 ? host : "[\(host)]:\(port)" }

    /// Impronta SHA256 nello stesso formato di `ssh-keygen -l`.
    static func fingerprint(ofOpenSSH key: String) -> String {
        let parts = key.split(separator: " ")
        guard parts.count >= 2, let blob = Data(base64Encoded: String(parts[1])) else { return "?" }
        let digest = SHA256.hash(data: blob)
        let b64 = Data(digest).base64EncodedString().replacingOccurrences(of: "=", with: "")
        return "SHA256:\(b64)"
    }

    static func keyType(ofOpenSSH key: String) -> String {
        let type = key.split(separator: " ").first.map(String.init) ?? "?"
        switch type {
        case "ssh-ed25519": return "ED25519"
        case "ssh-rsa": return "RSA"
        case let t where t.hasPrefix("ecdsa-sha2-"): return "ECDSA"
        default: return type
        }
    }
}

enum HostKeyCheck: Sendable {
    case unknown
    case changed(previousFingerprint: String)
}

struct HostKeyRejected: Error {}

/// Archivio delle chiavi host fidate ("trust on first use"),
/// salvato in ~/Library/Application Support/FinderSSH/known_hosts.json.
final class KnownHostsStore: @unchecked Sendable {
    static let shared = KnownHostsStore()

    private let lock = NSLock()
    private var entries: [String: String] = [:]
    private let fileURL: URL

    private init() {
        fileURL = AppDataDirectory.url.appendingPathComponent("known_hosts.json")
        do {
            try AppDataDirectory.prepare()
        } catch {
            ConnectionLog.log(.error, "Finder SSH", String(localized: "Le chiavi dei server accettate non potranno essere salvate: \(error.localizedDescription)"))
        }
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            entries = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: fileURL))
        } catch {
            ConnectionLog.log(.error, "Finder SSH", String(localized: "Impossibile leggere le chiavi dei server accettate da \(fileURL.path): \(error.localizedDescription)"))
        }
    }

    private func key(_ host: String, _ port: Int) -> String {
        "\(host.lowercased()):\(port)"
    }

    func lookup(host: String, port: Int) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key(host, port)]
    }

    func trust(host: String, port: Int, openSSH: String) {
        lock.lock()
        entries[key(host, port)] = openSSH
        let snapshot = entries
        lock.unlock()
        persist(snapshot)
    }

    func forget(host: String, port: Int) {
        lock.lock()
        entries.removeValue(forKey: key(host, port))
        let snapshot = entries
        lock.unlock()
        persist(snapshot)
    }

    private func persist(_ snapshot: [String: String]) {
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            let reason = AppDataDirectory.describeWriteFailure(fileURL, error: error)
            ConnectionLog.log(.error, "Finder SSH", String(localized: "Chiave del server non salvata, verrà chiesta di nuovo alla prossima apertura dell'app: \(reason)"))
        }
    }
}

/// Validatore della chiave host: se la chiave è già nota la accetta,
/// altrimenti chiede all'utente (tramite `ask`) come fa `ssh` da terminale.
final class TOFUHostKeyValidator: NIOSSHClientServerAuthenticationDelegate, @unchecked Sendable {
    typealias AskHandler = @Sendable (HostKeyInfo, HostKeyCheck) async -> Bool

    let host: String
    let port: Int
    let ask: AskHandler

    init(host: String, port: Int, ask: @escaping AskHandler) {
        self.host = host
        self.port = port
        self.ask = ask
    }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let openSSH = String(openSSHPublicKey: hostKey)
        let store = KnownHostsStore.shared
        let stored = store.lookup(host: host, port: port)
        let log = ConnectionLogger(source: "\(host):\(port)")
        let description = "\(HostKeyInfo.keyType(ofOpenSSH: openSSH)) \(HostKeyInfo.fingerprint(ofOpenSSH: openSSH))"

        if stored == openSSH {
            log.info(String(localized: "Chiave del server già nota e verificata: \(description)."))
            validationCompletePromise.succeed(())
            return
        }
        if stored == nil {
            log.info(String(localized: "Chiave del server sconosciuta (\(description)): richiesta conferma."))
        } else {
            log.warning(String(localized: "La chiave del server è CAMBIATA (\(description)): richiesta conferma."))
        }

        let info = HostKeyInfo(
            host: host,
            port: port,
            keyType: HostKeyInfo.keyType(ofOpenSSH: openSSH),
            fingerprint: HostKeyInfo.fingerprint(ofOpenSSH: openSSH),
            openSSH: openSSH
        )
        let check: HostKeyCheck = stored.map { .changed(previousFingerprint: HostKeyInfo.fingerprint(ofOpenSSH: $0)) } ?? .unknown
        let host = self.host, port = self.port, ask = self.ask

        Task {
            if await ask(info, check) {
                log.info(String(localized: "Chiave del server accettata e memorizzata."))
                store.trust(host: host, port: port, openSSH: openSSH)
                validationCompletePromise.succeed(())
            } else {
                log.warning(String(localized: "Chiave del server rifiutata: connessione annullata."))
                validationCompletePromise.fail(HostKeyRejected())
            }
        }
    }
}
