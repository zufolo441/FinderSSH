import Foundation
import Logging

/// Registro delle connessioni: fasi, chiave del server, autenticazione, errori.
/// Le password e le passphrase non vengono mai registrate.
@MainActor
final class ConnectionLog: ObservableObject {
    static let shared = ConnectionLog()

    enum Level: Int, Comparable, CaseIterable, Sendable {
        case debug, info, warning, error

        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }

        var symbol: String {
            switch self {
            case .debug: return "·"
            case .info: return "ℹ︎"
            case .warning: return "⚠︎"
            case .error: return "✖︎"
            }
        }
    }

    struct Entry: Identifiable, Sendable {
        let id = UUID()
        let date: Date
        let level: Level
        /// Connessione a cui si riferisce (nome del server) oppure "SSH" per i messaggi della libreria.
        let source: String
        let message: String

        var line: String {
            "\(Entry.timeFormatter.string(from: date)) \(level.symbol) [\(source)] \(message)"
        }

        static let timeFormatter: DateFormatter = {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
            return f
        }()
    }

    @Published private(set) var entries: [Entry] = []
    private let maxEntries = 3000

    func add(_ level: Level, _ source: String, _ message: String) {
        entries.append(Entry(date: Date(), level: level, source: source, message: message))
        if entries.count > maxEntries { entries.removeFirst(entries.count - maxEntries) }
    }

    func clear() { entries.removeAll() }

    func text(of list: [Entry]) -> String {
        list.map(\.line).joined(separator: "\n")
    }

    /// Registra da qualunque thread.
    nonisolated static func log(_ level: Level, _ source: String, _ message: String) {
        let date = Date()
        Task { @MainActor in
            shared.entries.append(Entry(date: date, level: level, source: source, message: message))
            if shared.entries.count > shared.maxEntries {
                shared.entries.removeFirst(shared.entries.count - shared.maxEntries)
            }
        }
    }

    // MARK: - Messaggi della libreria SSH (swift-log)

    /// Inoltra al registro anche i messaggi della libreria SSH (Citadel / SwiftNIO SSH).
    nonisolated static func bootstrapLibraryLogging() {
        LoggingSystem.bootstrap { label in
            MultiplexLogHandler([StreamLogHandler.standardError(label: label), LibraryLogHandler(label: label)])
        }
    }
}

/// Riceve i messaggi di swift-log e li aggiunge al registro.
private struct LibraryLogHandler: LogHandler {
    let label: String
    var metadata: Logger.Metadata = [:]
    var logLevel: Logger.Level = .info

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { metadata[key] }
        set { metadata[key] = newValue }
    }

    func log(event: LogEvent) {
        forward(level: event.level, message: event.message, metadata: event.metadata, error: event.error)
    }

    private func forward(level: Logger.Level, message: Logger.Message, metadata: Logger.Metadata?, error: (any Error)?) {
        let mapped: ConnectionLog.Level
        switch level {
        case .trace, .debug: mapped = .debug
        case .info, .notice: mapped = .info
        case .warning: mapped = .warning
        case .error, .critical: mapped = .error
        }
        var text = "\(message)"
        if let error { text += " – \(error)" }
        let all = self.metadata.merging(metadata ?? [:]) { $1 }
        if !all.isEmpty {
            text += " " + all.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        }
        let short = label.split(separator: ".").suffix(2).joined(separator: ".")
        ConnectionLog.log(mapped, "SSH \(short)", text)
    }
}

/// Scrive nel registro i messaggi di una connessione.
struct ConnectionLogger: Sendable {
    let source: String

    func debug(_ message: String) { ConnectionLog.log(.debug, source, message) }
    func info(_ message: String) { ConnectionLog.log(.info, source, message) }
    func warning(_ message: String) { ConnectionLog.log(.warning, source, message) }
    func error(_ message: String) { ConnectionLog.log(.error, source, message) }
}

/// Chiede al server quali metodi di autenticazione accetta, usando `ssh` di sistema
/// col metodo "none" (nessuna credenziale inviata). Serve a spiegare un rifiuto: la libreria SSH
/// dell'app scarta i metodi che non conosce, come "keyboard-interactive".
enum AuthMethodsProbe {
    static func serverMethods(host: String, port: Int, username: String) async -> [String]? {
        await Task.detached(priority: .userInitiated) { () -> [String]? in
            let fm = FileManager.default
            var arguments = ["-v", "-F", "/dev/null", "-o", "BatchMode=yes", "-o", "PreferredAuthentications=none",
                             "-o", "ConnectTimeout=8", "-o", "NumberOfPasswordPrompts=0", "-p", String(port)]
            // La chiave del server già verificata da Finder SSH: nessuna domanda, nessuna modifica a ~/.ssh.
            var knownHostsURL: URL?
            if let key = KnownHostsStore.shared.lookup(host: host, port: port) {
                let url = fm.temporaryDirectory.appendingPathComponent("fssh-probe-\(UUID().uuidString)")
                let field = port == 22 ? host : "[\(host)]:\(port)"
                try? "\(field) \(key)\n".write(to: url, atomically: true, encoding: .utf8)
                knownHostsURL = url
                arguments += ["-o", "UserKnownHostsFile=\(url.path)", "-o", "StrictHostKeyChecking=yes"]
            } else {
                arguments += ["-o", "UserKnownHostsFile=/dev/null", "-o", "StrictHostKeyChecking=no"]
            }
            defer { if let knownHostsURL { try? fm.removeItem(at: knownHostsURL) } }
            arguments += ["-l", username, host, "true"]

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
            process.arguments = arguments
            var env = ProcessInfo.processInfo.environment
            env["LC_ALL"] = "C"
            env.removeValue(forKey: "SSH_AUTH_SOCK")
            process.environment = env
            let pipe = Pipe()
            process.standardError = pipe
            process.standardOutput = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            do { try process.run() } catch { return nil }
            let deadline = Date().addingTimeInterval(15)
            while process.isRunning && Date() < deadline { usleep(50_000) }
            if process.isRunning { process.terminate() }
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let marker = "Authentications that can continue: "
            guard let line = output.components(separatedBy: .newlines).last(where: { $0.contains(marker) }),
                  let range = line.range(of: marker) else { return nil }
            return line[range.upperBound...].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }.value
    }
}
