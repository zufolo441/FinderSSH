import Foundation
import Citadel
import NIOCore
import NIOSSH

enum SessionError: LocalizedError {
    case keyFileUnreadable(String)
    case passphraseRequired
    case wrongPassphrase
    case unsupportedKey(String)
    case sftpUnavailable
    /// Il server non accetta il metodo "password"; `serverMethods` sono quelli che accetta (se noti).
    case passwordMethodNotAccepted(serverMethods: [String]?)
    /// Il server non accetta le chiavi SSH.
    case publicKeyMethodNotAccepted(serverMethods: [String]?)

    var errorDescription: String? {
        switch self {
        case .keyFileUnreadable(let path):
            return String(localized: "Impossibile leggere la chiave privata in \(path).")
        case .passphraseRequired:
            return String(localized: "La chiave privata è protetta da una passphrase.")
        case .wrongPassphrase:
            return String(localized: "La passphrase della chiave non è corretta.")
        case .unsupportedKey(let reason):
            return reason
        case .sftpUnavailable:
            return String(localized: "Il server non offre il sottosistema SFTP (necessario per sfogliare i file).")
        case .passwordMethodNotAccepted(let methods):
            var text = String(localized: "Il server non accetta l'accesso con password (metodo SSH “password”): la password non è stata nemmeno verificata.")
            if let methods, !methods.isEmpty {
                text += "\n\n" + String(localized: "Metodi accettati dal server: \(methods.joined(separator: ", ")).")
            }
            text += "\n\n" + String(localized: "Per accedere con la password, abilita sul server “PasswordAuthentication yes” in /etc/ssh/sshd_config e riavvia il servizio SSH; in alternativa usa una chiave SSH.")
            return text
        case .publicKeyMethodNotAccepted(let methods):
            var text = String(localized: "Il server non accetta l'accesso con chiave SSH.")
            if let methods, !methods.isEmpty {
                text += "\n\n" + String(localized: "Metodi accettati dal server: \(methods.joined(separator: ", ")).")
            }
            return text
        }
    }
}

/// Una connessione SSH attiva con il relativo canale SFTP.
/// `SFTPClient` gestisce richieste concorrenti, quindi i metodi possono essere chiamati in parallelo.
final class SFTPSession: @unchecked Sendable {
    let client: SSHClient
    let sftp: SFTPClient

    /// Dimensione dei blocchi letti/scritti e numero di richieste contemporanee.
    static let chunkSize = 32_000
    static let window = 16

    private init(client: SSHClient, sftp: SFTPClient) {
        self.client = client
        self.sftp = sftp
    }

    // MARK: - Connessione

    static func connect(
        profile: ConnectionProfile,
        password: String?,
        passphrase: String?,
        validator: TOFUHostKeyValidator
    ) async throws -> SFTPSession {
        let username = profile.trimmedUser
        let log = ConnectionLogger(source: profile.displayName)
        let makeAuth: @Sendable () -> SSHAuthenticationMethod

        log.info(String(localized: "Connessione a \(profile.trimmedHost):\(profile.port) come “\(username)”…"))
        switch profile.auth {
        case .password:
            let pwd = password ?? ""
            log.info(String(localized: "Autenticazione con password (la password non viene registrata)."))
            makeAuth = { .custom(PasswordAuthDelegate(username: username, password: pwd, log: log)) }
        case .privateKey:
            log.info(String(localized: "Autenticazione con chiave SSH: \(profile.privateKeyPath)."))
            let key: NIOSSHPrivateKey
            do {
                key = try OpenSSHKeyParser.load(path: profile.expandedKeyPath, passphrase: passphrase)
            } catch {
                log.error(String(localized: "Chiave privata non utilizzabile: \(ErrorText.describe(error))"))
                throw error
            }
            makeAuth = { .custom(PrivateKeyAuthDelegate(username: username, key: key, log: log)) }
        }

        var settings = SSHClientSettings(
            host: profile.trimmedHost,
            port: profile.port,
            authenticationMethod: makeAuth,
            hostKeyValidator: .custom(validator)
        )
        settings.connectTimeout = .seconds(20)

        let client: SSHClient
        do {
            client = try await SSHClient.connect(to: settings)
        } catch where error is MethodNotAccepted || ErrorText.isAuthenticationFailure(error) {
            // Accesso rifiutato: password o chiave sbagliate, oppure metodo non accettato dal server.
            // La libreria SSH non riporta i metodi che non conosce (es. "keyboard-interactive"):
            // chiediamo l'elenco completo al server con ssh di sistema, senza inviare credenziali.
            log.info(String(localized: "Accesso rifiutato: richiesta al server dei metodi di autenticazione accettati…"))
            let methods = await AuthMethodsProbe.serverMethods(host: profile.trimmedHost, port: profile.port, username: username)
            guard let methods else {
                log.warning(String(localized: "Impossibile ottenere l'elenco dei metodi accettati dal server."))
                throw error
            }
            log.info(String(localized: "Metodi accettati dal server: \(methods.joined(separator: ", "))."))
            switch profile.auth {
            case .password where !methods.contains("password"):
                throw SessionError.passwordMethodNotAccepted(serverMethods: methods)
            case .privateKey where !methods.contains("publickey"):
                throw SessionError.publicKeyMethodNotAccepted(serverMethods: methods)
            case .password:
                log.error(String(localized: "Il server accetta le password, ma ha rifiutato quella inviata."))
            case .privateKey:
                log.error(String(localized: "Il server accetta le chiavi SSH, ma ha rifiutato questa: probabilmente non è tra le chiavi autorizzate (authorized_keys) per questo utente."))
            }
            throw error
        }
        log.info(String(localized: "Autenticazione riuscita."))
        do {
            let sftp = try await client.openSFTP()
            log.info(String(localized: "Canale SFTP aperto."))
            return SFTPSession(client: client, sftp: sftp)
        } catch {
            log.error(String(localized: "Apertura del canale SFTP non riuscita: \(ErrorText.describe(error))"))
            try? await client.close()
            throw SessionError.sftpUnavailable
        }
    }

    func onDisconnect(_ handler: @escaping @Sendable () -> Void) {
        client.onDisconnect(perform: handler)
    }

    func close() async {
        try? await sftp.close()
        try? await client.close()
    }

    // MARK: - Navigazione

    func realPath(_ path: String) async throws -> String {
        try await sftp.getRealPath(atPath: path)
    }

    func attributes(_ path: String) async throws -> SFTPFileAttributes {
        try await sftp.getAttributes(at: path)
    }

    func exists(_ path: String) async -> Bool {
        (try? await sftp.getAttributes(at: path)) != nil
    }

    func list(_ path: String) async throws -> [RemoteItem] {
        let names = try await sftp.listDirectory(atPath: path)
        var items = names
            .flatMap(\.components)
            .filter { $0.filename != "." && $0.filename != ".." }
            .map { RemoteItem(component: $0, parent: path) }

        // Per i link simbolici bisogna sapere se puntano a una cartella.
        let linkIndices = items.indices.filter { items[$0].isSymlink }
        if !linkIndices.isEmpty {
            let resolved = await withTaskGroup(of: (Int, Bool).self) { group -> [(Int, Bool)] in
                for i in linkIndices {
                    let p = items[i].path
                    group.addTask {
                        let attrs = try? await self.sftp.getAttributes(at: p)
                        return (i, RemoteItem.isDirectoryMode(attrs?.permissions))
                    }
                }
                var out: [(Int, Bool)] = []
                for await r in group { out.append(r) }
                return out
            }
            for (i, isDir) in resolved {
                items[i].markAsDirectoryLink(isDir)
            }
        }
        return items
    }

    // MARK: - Operazioni sui file

    func createDirectory(_ path: String) async throws {
        try await sftp.createDirectory(atPath: path)
    }

    func rename(_ from: String, to: String) async throws {
        try await sftp.rename(at: from, to: to)
    }

    /// Elimina file e cartelle (ricorsivamente). I link vengono rimossi senza seguirli.
    func remove(_ item: RemoteItem) async throws {
        if item.kind == .directory {
            for child in try await list(item.path) {
                try Task.checkCancellation()
                try await remove(child)
            }
            try await sftp.rmdir(at: item.path)
        } else {
            try await sftp.remove(at: item.path)
        }
    }

    // MARK: - Download

    /// Scarica un file o una cartella (ricorsivamente) in `localURL`.
    func download(_ item: RemoteItem, to localURL: URL, progress: ProgressCounter?, followLinks: Bool = true) async throws {
        try Task.checkCancellation()
        if item.isDirectory {
            // Dentro le cartelle non seguiamo i link a cartelle per evitare cicli.
            if item.isSymlink && !followLinks { return }
            try FileManager.default.createDirectory(at: localURL, withIntermediateDirectories: true)
            for child in try await list(item.path) {
                try await download(child, to: localURL.appendingPathComponent(child.name), progress: progress, followLinks: false)
            }
        } else if item.kind != .other {
            try await downloadFile(item.path, to: localURL, progress: progress)
        }
    }

    func downloadFile(_ remotePath: String, to localURL: URL, progress: ProgressCounter?) async throws {
        let file = try await sftp.openFile(filePath: remotePath, flags: .read)
        do {
            try await Self.copy(from: file, to: localURL, progress: progress)
            try? await file.close()
        } catch {
            try? await file.close()
            try? FileManager.default.removeItem(at: localURL)
            throw error
        }
    }

    private static func copy(from file: SFTPFile, to localURL: URL, progress: ProgressCounter?) async throws {
        let total = (try? await file.readAttributes())?.size ?? 0
        guard FileManager.default.createFile(atPath: localURL.path, contents: nil) else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: localURL.path])
        }
        let handle = try FileHandle(forWritingTo: localURL)
        defer { try? handle.close() }

        let chunk = UInt64(chunkSize)
        var nextOffset: UInt64 = 0

        // Letture in parallelo (fino a `window` richieste in volo), scritture in ordine di arrivo.
        try await withThrowingTaskGroup(of: (UInt64, Data).self) { group in
            var inFlight = 0
            while nextOffset < total && inFlight < window {
                let off = nextOffset
                let len = UInt32(min(chunk, total - off))
                group.addTask { (off, try await readFully(file, offset: off, length: len)) }
                nextOffset += UInt64(len)
                inFlight += 1
            }
            while let result = try await group.next() {
                inFlight -= 1
                let (off, data) = result
                try handle.seek(toOffset: off)
                try handle.write(contentsOf: data)
                progress?.add(UInt64(data.count))
                try Task.checkCancellation()
                if nextOffset < total {
                    let off = nextOffset
                    let len = UInt32(min(chunk, total - off))
                    group.addTask { (off, try await readFully(file, offset: off, length: len)) }
                    nextOffset += UInt64(len)
                    inFlight += 1
                }
            }
        }

        // Il file potrebbe essere cresciuto (o la dimensione era sconosciuta): leggi fino a EOF.
        var off = total
        while true {
            try Task.checkCancellation()
            let buf = try await file.read(from: off, length: UInt32(chunk))
            if buf.readableBytes == 0 { break }
            try handle.seek(toOffset: off)
            try handle.write(contentsOf: Data(buf.readableBytesView))
            off += UInt64(buf.readableBytes)
            progress?.add(UInt64(buf.readableBytes))
        }
    }

    private static func readFully(_ file: SFTPFile, offset: UInt64, length: UInt32) async throws -> Data {
        var data = Data(capacity: Int(length))
        while data.count < Int(length) {
            let buf = try await file.read(from: offset + UInt64(data.count), length: length - UInt32(data.count))
            if buf.readableBytes == 0 { break } // EOF
            data.append(contentsOf: buf.readableBytesView)
        }
        return data
    }

    // MARK: - Upload

    /// Carica un file o una cartella locale (ricorsivamente) dentro `directory`.
    func upload(_ localURL: URL, toDirectory directory: String, progress: ProgressCounter?) async throws {
        try Task.checkCancellation()
        let remote = RemoteItem.join(directory, localURL.lastPathComponent)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: localURL.path, isDirectory: &isDir) else { return }

        if isDir.boolValue {
            if !(await exists(remote)) {
                try await sftp.createDirectory(atPath: remote)
            }
            let children = try FileManager.default.contentsOfDirectory(
                at: localURL, includingPropertiesForKeys: nil, options: [])
            for child in children {
                try await upload(child, toDirectory: remote, progress: progress)
            }
        } else {
            try await uploadFile(localURL, to: remote, progress: progress)
        }
    }

    func uploadFile(_ localURL: URL, to remotePath: String, progress: ProgressCounter?) async throws {
        let handle = try FileHandle(forReadingFrom: localURL)
        defer { try? handle.close() }

        let file = try await sftp.openFile(filePath: remotePath, flags: [.write, .create, .truncate])
        do {
            try await withThrowingTaskGroup(of: Int.self) { group in
                var offset: UInt64 = 0
                var inFlight = 0
                var eof = false
                while true {
                    while !eof && inFlight < Self.window {
                        guard let data = try handle.read(upToCount: Self.chunkSize), !data.isEmpty else {
                            eof = true
                            break
                        }
                        let off = offset
                        offset += UInt64(data.count)
                        inFlight += 1
                        group.addTask {
                            try await file.write(ByteBuffer(bytes: data), at: off)
                            return data.count
                        }
                    }
                    guard let written = try await group.next() else { break }
                    inFlight -= 1
                    progress?.add(UInt64(written))
                    try Task.checkCancellation()
                }
            }
            try await file.close()
        } catch {
            try? await file.close()
            throw error
        }
    }
}

// MARK: - Conversione dagli oggetti di Citadel

extension RemoteItem {
    init(component: SFTPPathComponent, parent: String) {
        let attrs = component.attributes
        let kind = RemoteItem.kind(fromMode: attrs.permissions)

        // longname è nel formato di `ls -l`: permessi, link, utente, gruppo, ...
        let fields = component.longname.split(separator: " ", omittingEmptySubsequences: true)
        let owner = fields.count > 3 ? String(fields[2]) : attrs.uidgid.map { String($0.userId) } ?? "--"
        let group = fields.count > 3 ? String(fields[3]) : attrs.uidgid.map { String($0.groupId) } ?? "--"

        self.init(
            name: component.filename,
            path: RemoteItem.join(parent, component.filename),
            kind: kind,
            isDirectory: kind == .directory,
            size: attrs.size,
            modified: attrs.accessModificationTime?.modificationTime,
            accessed: attrs.accessModificationTime?.accessTime,
            permissions: attrs.permissions,
            owner: owner,
            group: group
        )
    }
}

// MARK: - Messaggi d'errore leggibili

enum ErrorText {
    static func describe(_ error: Error) -> String {
        if let e = error as? SessionError {
            return e.localizedDescription
        }
        if error is HostKeyRejected {
            return String(localized: "Connessione annullata: la chiave del server non è stata accettata.")
        }
        if isAuthenticationFailure(error) {
            return String(localized: "Autenticazione non riuscita: controlla nome utente, password o chiave.")
        }
        if let status = error as? SFTPMessage.Status {
            return describe(status)
        }
        if let e = error as? SFTPError {
            switch e {
            case .errorStatus(let status):
                return describe(status)
            case .connectionClosed:
                return String(localized: "Connessione al server chiusa.")
            default:
                return String(localized: "Errore SFTP (\(String(describing: e))).")
            }
        }
        if error is CancellationError {
            return String(localized: "Operazione annullata.")
        }
        if let e = error as? LocalizedError, let d = e.errorDescription {
            return d
        }
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain || ns.domain == NSPOSIXErrorDomain {
            return ns.localizedDescription
        }
        return String(describing: error)
    }

    private static func describe(_ status: SFTPMessage.Status) -> String {
        switch status.errorCode {
        case .noSuchFile: return String(localized: "Il file o la cartella non esiste.")
        case .permissionDenied: return String(localized: "Non hai i permessi necessari.")
        case .eof: return String(localized: "Fine del file inattesa.")
        case .unsupportedOperation: return String(localized: "Operazione non supportata dal server.")
        case .noConnection, .connectionLost: return String(localized: "Connessione al server persa.")
        default:
            return status.message.isEmpty ? String(localized: "Operazione non riuscita sul server.") : status.message
        }
    }

    static func isAuthenticationFailure(_ error: Error) -> Bool {
        if error is AuthenticationFailed || error is PublicKeyRejected || error is PasswordRejected { return true }
        if let e = error as? SSHClientError, case .allAuthenticationOptionsFailed = e { return true }
        return false
    }
}
