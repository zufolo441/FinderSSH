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

    /// Indirizzo IP locale della connessione TCP (es. quello sul cavo Thunderbolt).
    var localIPAddress: String? { client.localIPAddress }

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
    /// Elimina un elemento; le cartelle con tutto il contenuto, in parallelo come i trasferimenti:
    /// si esplora l'albero, si eliminano file e link, poi le cartelle dalle più interne.
    func remove(_ item: RemoteItem) async throws {
        guard item.kind == .directory else {
            try await sftp.remove(at: item.path)
            return
        }
        var levels: [[String]] = []
        var entries: [String] = []
        var level = [item.path]
        while !level.isEmpty {
            levels.append(level)
            let listings = try await Self.map(level) { try await self.list($0) }
            level = []
            for child in listings.joined() {
                if child.kind == .directory { level.append(child.path) } else { entries.append(child.path) }
            }
        }
        try await Self.forEach(entries) { try await self.sftp.remove(at: $0) }
        for level in levels.reversed() {
            try await Self.forEach(level) { try await self.sftp.rmdir(at: $0) }
        }
    }

    // MARK: - Download

    /// Scarica un file o una cartella (ricorsivamente) in `localURL`, come farebbe il Finder:
    /// dentro le cartelle i link simbolici restano link (essenziale per app e framework),
    /// e vengono conservati permessi e date di modifica.
    /// L'elemento scaricato, se è un link, viene invece seguito.
    func download(_ item: RemoteItem, to localURL: URL, progress: ProgressCounter?) async throws {
        try Task.checkCancellation()
        guard item.kind != .other else { return }
        // Attributi veri dell'elemento: per un link, quelli della sua destinazione.
        var mode = item.permissions
        var modified = item.modified
        if item.isSymlink, let attrs = try? await sftp.getAttributes(at: item.path) {
            mode = attrs.permissions
            modified = attrs.accessModificationTime?.modificationTime
        }
        if item.isDirectory {
            try FileManager.default.createDirectory(at: localURL, withIntermediateDirectories: true)
            try await downloadTree(item.path, into: localURL, progress: progress)
            mode = mode.map { $0 | 0o700 }
        } else {
            try await downloadFile(item.path, to: localURL, progress: progress)
        }
        Self.applyLocal(mode: mode, modified: modified, to: localURL)
    }

    /// Scarica il contenuto di una cartella. Su un server reale ogni file costa alcuni scambi col server,
    /// quindi si lavora in parallelo: prima si esplorano le cartelle (più alla volta), creando cartelle e
    /// annotando file e link; poi si copiano file e link (fino a `parallelFiles` alla volta); infine si
    /// applicano permessi e date alle cartelle, dopo che il loro contenuto non cambia più.
    private func downloadTree(_ remoteRoot: String, into localRoot: URL, progress: ProgressCounter?) async throws {
        let fm = FileManager.default
        var files: [(remote: RemoteItem, local: URL)] = []
        var links: [(remote: String, local: URL)] = []
        var folders: [(local: URL, mode: UInt32?, modified: Date?)] = []

        var level: [(remote: String, local: URL)] = [(remoteRoot, localRoot)]
        while !level.isEmpty {
            let listings = try await Self.map(level) { dir in (dir, try await self.list(dir.remote)) }
            var next: [(remote: String, local: URL)] = []
            for (dir, children) in listings {
                var seen = Set<String>()
                for child in children {
                    // Nomi non validi o ripetuti (server anomalo): mai scrivere fuori dalla cartella.
                    guard !child.name.isEmpty, !child.name.contains("/"), child.name != ".", child.name != "..",
                          seen.insert(child.name).inserted else { continue }
                    let local = dir.local.appendingPathComponent(child.name)
                    // Non si scrive mai attraverso un link già presente.
                    if (try? fm.destinationOfSymbolicLink(atPath: local.path)) != nil {
                        throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: local.path])
                    }
                    switch child.kind {
                    case .symlink:
                        links.append((child.path, local))
                    case .directory:
                        try fm.createDirectory(at: local, withIntermediateDirectories: true)
                        folders.append((local, child.permissions, child.modified))
                        next.append((child.path, local))
                    case .file:
                        files.append((child, local))
                    case .other:
                        continue
                    }
                }
            }
            level = next
        }

        try await Self.forEach(links) { link in
            let target = try await self.sftp.readLink(at: link.remote)
            let fm = FileManager.default
            if fm.fileExists(atPath: link.local.path) { try fm.removeItem(at: link.local) }
            try fm.createSymbolicLink(atPath: link.local.path, withDestinationPath: target)
        }
        try await Self.forEach(files) { file in
            try await self.downloadFile(file.remote.path, to: file.local, progress: progress)
            Self.applyLocal(mode: file.remote.permissions, modified: file.remote.modified, to: file.local)
        }
        // Dalle cartelle più interne, quando il loro contenuto non cambia più. Le cartelle restano
        // sempre accessibili e scrivibili dal proprietario: una cartella in sola lettura non si potrebbe
        // né copiare (il sistema la ricrea già bloccata e non riesce a riempirla) né eliminare.
        for folder in folders.reversed() {
            Self.applyLocal(mode: folder.mode.map { $0 | 0o700 }, modified: folder.modified, to: folder.local)
        }
    }

    /// Permessi (senza setuid/setgid) e data di modifica di un elemento locale, mai attraverso un link.
    private static func applyLocal(mode: UInt32?, modified: Date?, to url: URL) {
        let fm = FileManager.default
        guard (try? fm.destinationOfSymbolicLink(atPath: url.path)) == nil else { return }
        var attributes: [FileAttributeKey: Any] = [:]
        if let mode { attributes[.posixPermissions] = NSNumber(value: mode & 0o1777) }
        if let modified { attributes[.modificationDate] = modified }
        if !attributes.isEmpty { try? fm.setAttributes(attributes, ofItemAtPath: url.path) }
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

    /// Carica un file o una cartella locale (ricorsivamente) dentro `directory`, come farebbe il Finder:
    /// dentro le cartelle i link simbolici restano link, e vengono conservati permessi e date di modifica.
    /// L'elemento caricato, se è un link, viene invece seguito.
    /// Un pacchetto (es. una .app) già presente viene sostituito per intero, non unito.
    func upload(_ localURL: URL, toDirectory directory: String, progress: ProgressCounter?) async throws {
        try Task.checkCancellation()
        let resolved = localURL.resolvingSymlinksInPath()
        let remote = RemoteItem.join(directory, localURL.lastPathComponent)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDir) else { return }
        if isDir.boolValue {
            if RemoteItem.packageType(name: localURL.lastPathComponent, isDirectory: true) != nil,
               let existing = try? await sftp.getLinkAttributes(at: remote) {
                try await remove(RemoteItem(component: SFTPPathComponent(filename: localURL.lastPathComponent, longname: "",
                                                                       attributes: existing), parent: directory))
            }
            try await uploadTree(resolved, to: remote, progress: progress)
        } else {
            try await uploadFile(resolved, to: remote, progress: progress)
            try await applyRemote(of: resolved, to: remote)
        }
    }

    /// Carica il contenuto di una cartella, in parallelo come `downloadTree`: si esplora la cartella locale,
    /// si creano le cartelle sul server (un livello alla volta, più cartelle insieme), poi si copiano
    /// link e file e infine si applicano permessi e date alle cartelle.
    private func uploadTree(_ localRoot: URL, to remoteRoot: String, progress: ProgressCounter?) async throws {
        let fm = FileManager.default
        var levels: [[(local: URL, remote: String)]] = []
        var files: [(local: URL, remote: String)] = []
        var links: [(target: String, remote: String)] = []

        var level: [(local: URL, remote: String)] = [(localRoot, remoteRoot)]
        while !level.isEmpty {
            levels.append(level)
            var next: [(local: URL, remote: String)] = []
            for dir in level {
                for child in try fm.contentsOfDirectory(at: dir.local, includingPropertiesForKeys: nil, options: []) {
                    try Task.checkCancellation()
                    let remoteChild = RemoteItem.join(dir.remote, child.lastPathComponent)
                    // attributesOfItem non segue i link.
                    switch (try fm.attributesOfItem(atPath: child.path))[.type] as? FileAttributeType {
                    case .typeSymbolicLink?:
                        links.append((try fm.destinationOfSymbolicLink(atPath: child.path), remoteChild))
                    case .typeDirectory?:
                        next.append((child, remoteChild))
                    case .typeRegular?:
                        files.append((child, remoteChild))
                    default:
                        continue
                    }
                }
            }
            level = next
        }

        for level in levels {
            try await Self.forEach(level) { dir in
                if !(await self.exists(dir.remote)) {
                    try await self.sftp.createDirectory(atPath: dir.remote)
                }
            }
        }
        try await Self.forEach(links) { link in
            if let existing = try? await self.sftp.getLinkAttributes(at: link.remote),
               RemoteItem.kind(fromMode: existing.permissions) != .directory {
                try await self.sftp.remove(at: link.remote)
            }
            try await self.sftp.createSymbolicLink(at: link.remote, pointingTo: link.target)
        }
        try await Self.forEach(files) { file in
            try await self.uploadFile(file.local, to: file.remote, progress: progress)
            try await self.applyRemote(of: file.local, to: file.remote)
        }
        // Dalle cartelle più interne, quando il loro contenuto non cambia più.
        for level in levels.reversed() {
            try await Self.forEach(level) { dir in try await self.applyRemote(of: dir.local, to: dir.remote) }
        }
    }

    // MARK: - Lavoro in parallelo

    /// Quanti file (o cartelle) si trasferiscono insieme. Ogni file ha già fino a `window` letture in volo.
    static let parallelFiles = 8

    /// Esegue `body` su tutti gli elementi, fino a `parallelFiles` alla volta; al primo errore annulla il resto.
    static func forEach<T: Sendable>(_ items: [T], _ body: @escaping @Sendable (T) async throws -> Void) async throws {
        _ = try await map(items) { try await body($0) }
    }

    /// Come `forEach`, restituendo i risultati nell'ordine degli elementi.
    static func map<T: Sendable, R: Sendable>(_ items: [T], _ body: @escaping @Sendable (T) async throws -> R) async throws -> [R] {
        guard !items.isEmpty else { return [] }
        return try await withThrowingTaskGroup(of: (Int, R).self) { group in
            var results = [R?](repeating: nil, count: items.count)
            var nextIndex = 0
            func startNext() {
                guard nextIndex < items.count else { return }
                let index = nextIndex, item = items[index]
                nextIndex += 1
                group.addTask { (index, try await body(item)) }
            }
            for _ in 0..<min(parallelFiles, items.count) { startNext() }
            while let (index, result) = try await group.next() {
                results[index] = result
                try Task.checkCancellation()
                startNext()
            }
            return results.map { $0! }
        }
    }

    /// Copia sul server permessi (senza setuid/setgid) e data di modifica di un elemento locale.
    private func applyRemote(of local: URL, to remote: String) async throws {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: local.path) else { return }
        var remoteAttributes = SFTPFileAttributes()
        if let mode = (attributes[.posixPermissions] as? NSNumber)?.uint32Value {
            remoteAttributes.permissions = mode & 0o1777
        }
        if let modified = attributes[.modificationDate] as? Date {
            remoteAttributes.accessModificationTime = .init(accessTime: modified, modificationTime: modified)
        }
        do {
            try await sftp.setAttributes(at: remote, to: remoteAttributes)
        } catch {
            ConnectionLog.log(.warning, "SFTP", String(localized: "Impossibile impostare permessi e data di \(remote): \(ErrorText.describe(error))"))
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
