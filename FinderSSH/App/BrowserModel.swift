import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Stato di una finestra del browser: connessione, cartella corrente, selezione, trasferimenti.
@MainActor
final class BrowserModel: ObservableObject {
    enum ViewMode: String {
        case icons, list
    }

    enum ConnectionState: Equatable {
        case disconnected, connecting, connected
    }

    enum ActiveSheet: Identifiable {
        case connections(createNew: Bool)
        case editConnection(UUID)
        case quickConnect(DiscoveredServer)
        case addSubnet
        case password(PasswordPrompt)
        case newFolder
        case rename(RemoteItem)
        case goToFolder
        case about

        var id: String {
            switch self {
            case .connections: return "connections"
            case .editConnection(let id): return "edit-\(id)"
            case .quickConnect(let server): return "quick-\(server.id)"
            case .addSubnet: return "addSubnet"
            case .password(let p): return "password-\(p.id)"
            case .newFolder: return "newFolder"
            case .rename(let item): return "rename-\(item.id)"
            case .goToFolder: return "goToFolder"
            case .about: return "about"
            }
        }
    }

    struct PasswordPrompt: Identifiable {
        enum Kind { case password, passphrase }
        let id = UUID()
        let profile: ConnectionProfile
        let kind: Kind
        var errorMessage: String?
    }

    struct HostKeyPrompt: Identifiable {
        let id = UUID()
        let info: HostKeyInfo
        let check: HostKeyCheck
        let continuation: CheckedContinuation<Bool, Never>
    }

    struct ErrorAlert: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        /// Mostra il pulsante "Mostra registro" (errori di connessione).
        var showsLog = false
    }

    struct UploadConflict: Identifiable {
        let id = UUID()
        let urls: [URL]
        let conflicting: [String]
        let directory: String
    }

    // MARK: - Stato pubblicato

    @Published private(set) var connectionState: ConnectionState = .disconnected
    @Published private(set) var profile: ConnectionProfile?
    @Published private(set) var currentPath = "/"
    @Published private(set) var homePath = "/"
    @Published private(set) var items: [RemoteItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false

    @Published var selection = Set<RemoteItem.ID>()
    @Published var sortOrder: [KeyPathComparator<RemoteItem>] = [
        KeyPathComparator(\RemoteItem.name, comparator: .localizedStandard),
    ]
    @Published var searchText = ""
    @Published var viewMode: ViewMode {
        didSet { UserDefaults.standard.set(viewMode.rawValue, forKey: "viewMode") }
    }
    @Published var showHidden: Bool {
        didSet { UserDefaults.standard.set(showHidden, forKey: "showHidden") }
    }
    @Published var showInspector = false
    @Published var showTransfers = false

    @Published var activeSheet: ActiveSheet?
    @Published var hostKeyPrompt: HostKeyPrompt?
    @Published var errorAlert: ErrorAlert?
    @Published var deleteCandidates: [RemoteItem] = []
    @Published var uploadConflict: UploadConflict?
    @Published var quickLookURL: URL?
    @Published private(set) var transfers: [Transfer] = []

    /// Cartelle aperte con la freccetta nella vista a elenco (percorsi).
    @Published private(set) var expanded = Set<String>()
    /// Contenuto già letto delle cartelle aperte con la freccetta.
    @Published private(set) var children: [String: [RemoteItem]] = [:]
    /// Cartelle di cui si sta leggendo il contenuto.
    @Published private(set) var loadingChildren = Set<String>()

    // MARK: - Stato interno

    private var session: SFTPSession?
    /// Connessione estemporanea (avviata da un server trovato in rete, non salvata).
    private var temporaryProfileID: UUID?
    /// Password o passphrase della connessione estemporanea, salvate solo se la si rende stabile.
    private var temporarySecret: (password: String?, passphrase: String?)
    private var connectTask: Task<Void, Never>?
    /// Si accorge se il Mac perde la rete usata dalla connessione (es. cavo staccato).
    private var linkWatcher: LinkWatcher?
    private var backStack: [String] = []
    private var forwardStack: [String] = []
    private var loadToken = 0
    private var previewCache: [String: (modified: Date?, url: URL)] = [:]
    private let store = ConnectionStore.shared

    init() {
        Self.cleanUpDragDirectory()
        viewMode = ViewMode(rawValue: UserDefaults.standard.string(forKey: "viewMode") ?? "") ?? .list
        showHidden = UserDefaults.standard.bool(forKey: "showHidden")
    }

    // MARK: - Proprietà derivate

    var isConnected: Bool { connectionState == .connected }

    var displayedItems: [RemoteItem] {
        var list = items
        if !showHidden { list.removeAll { $0.isHidden } }
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            list = list.filter { $0.name.localizedCaseInsensitiveContains(query) }
        }
        return list.sorted(using: sortOrder)
    }

    var selectedItems: [RemoteItem] {
        allLoadedItems.filter { selection.contains($0.id) }
    }

    /// Elementi della cartella corrente più quelli delle cartelle aperte con la freccetta.
    var allLoadedItems: [RemoteItem] {
        var result = items
        var seen = Set(items.map(\.id))
        for path in expanded {
            for child in children[path] ?? [] where seen.insert(child.id).inserted {
                result.append(child)
            }
        }
        return result
    }

    func item(withID id: RemoteItem.ID) -> RemoteItem? {
        items.first { $0.id == id } ?? allLoadedItems.first { $0.id == id }
    }

    /// Vista ramificata attiva: solo nella vista a elenco e senza ricerca, come nel Finder.
    var showsTree: Bool {
        viewMode == .list && searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Contenuto di una cartella aperta con la freccetta, filtrato e ordinato come la cartella corrente.
    func displayedChildren(of path: String) -> [RemoteItem] {
        var list = children[path] ?? []
        if !showHidden { list.removeAll { $0.isHidden } }
        return list.sorted(using: sortOrder)
    }

    /// Righe visibili nella vista a elenco, comprese quelle delle cartelle aperte.
    var visibleRows: [RemoteItem] {
        guard showsTree else { return displayedItems }
        return flatten(displayedItems)
    }

    /// Righe visibili sotto una cartella aperta con la freccetta.
    func visibleBranch(under path: String) -> [RemoteItem] {
        flatten(displayedChildren(of: path))
    }

    private func flatten(_ list: [RemoteItem]) -> [RemoteItem] {
        var result: [RemoteItem] = []
        func add(_ list: [RemoteItem]) {
            for item in list {
                result.append(item)
                if item.isDirectory, expanded.contains(item.path) {
                    add(displayedChildren(of: item.path))
                }
            }
        }
        add(list)
        return result
    }

    var visibleTransfers: [Transfer] { transfers.filter(\.isVisible) }
    var hasRunningTransfers: Bool { visibleTransfers.contains { $0.isRunning } }

    var windowTitle: String {
        guard profile != nil, connectionState != .disconnected else { return "Finder SSH" }
        if connectionState == .connecting { return profile?.displayName ?? "Finder SSH" }
        return currentPath == "/" ? "/" : (currentPath as NSString).lastPathComponent
    }

    var windowSubtitle: String {
        guard let profile, connectionState != .disconnected else { return "" }
        return profile.endpointDescription
    }

    var pathComponents: [(name: String, path: String)] {
        var result: [(String, String)] = [("/", "/")]
        var acc = ""
        for part in currentPath.split(separator: "/") {
            acc += "/" + part
            result.append((String(part), acc))
        }
        return result
    }

    // MARK: - Connessione

    func connect(_ profile: ConnectionProfile, password: String? = nil, passphrase: String? = nil) {
        if profile.id != temporaryProfileID {
            temporaryProfileID = nil
            temporarySecret = (nil, nil)
        }
        if let current = self.profile, current.id == profile.id, connectionState != .disconnected,
           password == nil, passphrase == nil {
            navigate(to: homePath)
            return
        }
        guard profile.isValid else {
            errorAlert = ErrorAlert(title: String(localized: "Connessione incompleta"),
                                    message: String(localized: "Indica almeno server, porta e nome utente."))
            return
        }
        disconnect()

        switch profile.auth {
        case .password:
            guard let pwd = password ?? Keychain.get(profile.passwordAccount) else {
                activeSheet = .password(PasswordPrompt(profile: profile, kind: .password))
                return
            }
            startConnection(profile, password: pwd, passphrase: nil)
        case .privateKey:
            startConnection(profile, password: nil, passphrase: passphrase ?? Keychain.get(profile.passphraseAccount))
        }
    }

    /// Connessione estemporanea a un server trovato in rete: non viene salvata
    /// (si può rendere stabile in seguito con "Salva come connessione").
    func connectTemporary(_ profile: ConnectionProfile, password: String?, passphrase: String?) {
        temporaryProfileID = profile.id
        temporarySecret = (password, passphrase)
        connect(profile, password: password, passphrase: passphrase)
    }

    var isTemporaryConnection: Bool {
        profile != nil && profile?.id == temporaryProfileID
    }

    /// Rende stabile la connessione estemporanea in corso: la aggiunge alle connessioni salvate.
    func saveTemporaryConnection() {
        guard isTemporaryConnection, let profile else { return }
        if let password = temporarySecret.password, !password.isEmpty {
            Keychain.set(password, for: profile.passwordAccount)
        }
        if let passphrase = temporarySecret.passphrase, !passphrase.isEmpty {
            Keychain.set(passphrase, for: profile.passphraseAccount)
        }
        temporaryProfileID = nil
        temporarySecret = (nil, nil)
        store.profiles.append(profile)
        activeSheet = .editConnection(profile.id)
    }

    /// Chiamato dal foglio della password.
    func submitSecret(_ secret: String, remember: Bool, for prompt: PasswordPrompt) {
        let account = prompt.kind == .password ? prompt.profile.passwordAccount : prompt.profile.passphraseAccount
        if prompt.profile.id == temporaryProfileID {
            // Connessione estemporanea: niente Portachiavi finché non viene salvata.
            if prompt.kind == .password { temporarySecret.password = secret } else { temporarySecret.passphrase = secret }
        } else if remember {
            Keychain.set(secret, for: account)
        }
        switch prompt.kind {
        case .password: connect(prompt.profile, password: secret)
        case .passphrase: connect(prompt.profile, passphrase: secret)
        }
    }

    private func startConnection(_ profile: ConnectionProfile, password: String?, passphrase: String?) {
        self.profile = profile
        connectionState = .connecting
        items = []
        selection = []

        connectTask = Task { [weak self] in
            let validator = TOFUHostKeyValidator(host: profile.trimmedHost, port: profile.port) { [weak self] info, check in
                guard let self else { return false }
                return await self.askHostKey(info, check)
            }
            do {
                let session = try await SFTPSession.connect(
                    profile: profile, password: password, passphrase: passphrase, validator: validator)
                guard let self, !Task.isCancelled else {
                    await session.close()
                    return
                }
                self.session = session
                session.onDisconnect { [weak self] in
                    Task { @MainActor in self?.handleRemoteDisconnect(session) }
                }
                RemoteServices.shared.check(profile.trimmedHost)
                self.linkWatcher = LinkWatcher(localAddress: session.localIPAddress,
                                               host: profile.trimmedHost, port: profile.port) { [weak self] in
                    self?.handleLinkLost(session)
                }
                self.homePath = (try? await session.realPath(".")) ?? "/"
                ConnectionLogger(source: profile.displayName).info(String(localized: "Connesso. Cartella Inizio: \(self.homePath)"))
                self.connectionState = .connected
                self.backStack = []
                self.forwardStack = []
                self.updateHistoryFlags()

                let initial = profile.initialPath.trimmingCharacters(in: .whitespaces)
                let start = initial.isEmpty ? self.homePath : self.expandTilde(initial)
                if !(await self.load(start, history: .none)) && start != self.homePath {
                    await self.load(self.homePath, history: .none)
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.connectionFailed(profile, error: error, usedPassword: password)
            }
        }
    }

    private func connectionFailed(_ profile: ConnectionProfile, error: Error, usedPassword: String?) {
        session = nil
        self.profile = nil
        connectionState = .disconnected
        ConnectionLogger(source: profile.displayName).error(String(localized: "Connessione non riuscita: \(ErrorText.describe(error))"))

        if let e = error as? SessionError {
            switch e {
            case .passphraseRequired:
                activeSheet = .password(PasswordPrompt(profile: profile, kind: .passphrase))
                return
            case .wrongPassphrase:
                Keychain.delete(profile.passphraseAccount)
                activeSheet = .password(PasswordPrompt(profile: profile, kind: .passphrase,
                                                       errorMessage: String(localized: "Passphrase errata, riprova.")))
                return
            case .passwordMethodNotAccepted, .publicKeyMethodNotAccepted:
                // Non è una password sbagliata: inutile richiederla.
                errorAlert = ErrorAlert(title: String(localized: "Metodo di accesso non accettato dal server"),
                                        message: e.localizedDescription, showsLog: true)
                return
            default:
                break
            }
        }
        if ErrorText.isAuthenticationFailure(error), profile.auth == .password {
            activeSheet = .password(PasswordPrompt(profile: profile, kind: .password,
                                                   errorMessage: String(localized: "Password errata o accesso negato, riprova.")))
            return
        }
        if error is HostKeyRejected { return }

        var message = ErrorText.describe(error)
        if !(error is SessionError) && !ErrorText.isAuthenticationFailure(error) {
            message = String(localized: "Impossibile connettersi a \(profile.trimmedHost):\(profile.port).\n\n\(message)")
        }
        errorAlert = ErrorAlert(title: String(localized: "Connessione non riuscita"), message: message, showsLog: true)
    }

    private func handleRemoteDisconnect(_ closed: SFTPSession) {
        guard session === closed, connectionState == .connected else { return }
        let name = profile?.displayName ?? "server"
        ConnectionLogger(source: name).warning(String(localized: "La connessione è stata chiusa dal server o dalla rete."))
        disconnect()
        errorAlert = ErrorAlert(title: String(localized: "Connessione interrotta"),
                                message: String(localized: "La connessione con \(name) è stata chiusa."), showsLog: true)
    }

    private func handleLinkLost(_ lost: SFTPSession) {
        guard session === lost, connectionState == .connected else { return }
        let name = profile?.displayName ?? "server"
        ConnectionLogger(source: name).warning(String(localized: "Il Mac non è più collegato alla rete usata da questa connessione."))
        disconnect()
        errorAlert = ErrorAlert(title: String(localized: "Connessione interrotta"),
                                message: String(localized: "Il Mac non è più collegato alla rete che portava a \(name) (per esempio è stato staccato il cavo o spento il Wi-Fi)."),
                                showsLog: true)
    }

    func disconnect() {
        if let profile, connectionState != .disconnected {
            ConnectionLogger(source: profile.displayName).info(
                connectionState == .connecting ? String(localized: "Connessione annullata.") : String(localized: "Disconnesso."))
        }
        connectTask?.cancel()
        connectTask = nil
        linkWatcher?.stop()
        linkWatcher = nil
        if let p = hostKeyPrompt {
            hostKeyPrompt = nil
            p.continuation.resume(returning: false)
        }
        for t in transfers where t.isRunning { t.cancel() }
        if let session {
            Task { await session.close() }
        }
        session = nil
        profile = nil
        connectionState = .disconnected
        items = []
        selection = []
        resetTree()
        currentPath = "/"
        backStack = []
        forwardStack = []
        updateHistoryFlags()
    }

    // MARK: - Chiave host

    private func askHostKey(_ info: HostKeyInfo, _ check: HostKeyCheck) async -> Bool {
        await withCheckedContinuation { continuation in
            hostKeyPrompt = HostKeyPrompt(info: info, check: check, continuation: continuation)
        }
    }

    func resolveHostKey(_ accept: Bool) {
        guard let prompt = hostKeyPrompt else { return }
        hostKeyPrompt = nil
        prompt.continuation.resume(returning: accept)
    }

    // MARK: - Navigazione

    private enum HistoryMode { case push, back, forward, none }

    func navigate(to path: String) {
        Task { await load(expandTilde(path), history: .push) }
    }

    func goBack() {
        guard let target = backStack.last else { return }
        Task { await load(target, history: .back) }
    }

    func goForward() {
        guard let target = forwardStack.last else { return }
        Task { await load(target, history: .forward) }
    }

    func goUp() {
        guard isConnected, currentPath != "/" else { return }
        let previous = currentPath
        Task {
            if await load(RemoteItem.parent(of: previous), history: .push) {
                selection = [previous]
            }
        }
    }

    func goHome() { navigate(to: homePath) }

    func refresh() {
        guard isConnected else { return }
        let keep = selection
        Task {
            if await load(currentPath, history: .none) {
                let loaded = Set(allLoadedItems.map(\.id))
                selection = keep.filter { loaded.contains($0) }
            }
        }
    }

    @discardableResult
    private func load(_ path: String, history: HistoryMode) async -> Bool {
        guard let session else { return false }
        loadToken += 1
        let token = loadToken
        isLoading = true
        defer { if token == loadToken { isLoading = false } }

        do {
            let canonical = (try? await session.realPath(path)) ?? path
            let list = try await session.list(canonical)
            guard token == loadToken else { return false }

            switch history {
            case .push:
                if canonical != currentPath {
                    backStack.append(currentPath)
                    forwardStack.removeAll()
                }
            case .back:
                forwardStack.append(currentPath)
                backStack.removeLast()
            case .forward:
                backStack.append(currentPath)
                forwardStack.removeLast()
            case .none:
                break
            }
            if canonical != currentPath { resetTree() }
            currentPath = canonical
            items = list
            selection = []
            searchText = ""
            updateHistoryFlags()
            if history == .none { await reloadExpanded() }
            return true
        } catch {
            guard token == loadToken else { return false }
            errorAlert = ErrorAlert(title: String(localized: "Impossibile aprire “\((path as NSString).lastPathComponent)”"),
                                    message: ErrorText.describe(error))
            return false
        }
    }

    // MARK: - Vista ramificata

    /// Apre o chiude una cartella con la freccetta. Con ⌥ apre anche le sottocartelle.
    func setExpanded(_ item: RemoteItem, _ open: Bool) {
        guard item.isExpandableFolder else { return }
        let recursive = NSEvent.modifierFlags.contains(.option)
        if open {
            Task { await expand(item.path, depth: recursive ? Self.maxRecursiveDepth : 0) }
        } else {
            collapse(item.path, recursive: recursive)
        }
    }

    func isExpanded(_ item: RemoteItem) -> Bool { expanded.contains(item.path) }

    /// Quanti livelli apre ⌥-clic sulla freccetta: ogni cartella costa una lettura sul server.
    private static let maxRecursiveDepth = 3

    private func expand(_ path: String, depth: Int) async {
        expanded.insert(path)
        if children[path] == nil || depth > 0 {
            guard await loadChildren(of: path) else { return }
        } else {
            Task { await loadChildren(of: path) }
        }
        guard depth > 0 else { return }
        for child in displayedChildren(of: path) where child.isExpandableFolder && !child.isSymlink {
            await expand(child.path, depth: depth - 1)
        }
    }

    private func collapse(_ path: String, recursive: Bool) {
        expanded.remove(path)
        if recursive {
            let prefix = path.hasSuffix("/") ? path : path + "/"
            expanded = expanded.filter { !$0.hasPrefix(prefix) }
        }
        // Gli elementi selezionati dentro la cartella chiusa non sono più visibili.
        let prefix = path.hasSuffix("/") ? path : path + "/"
        selection = selection.filter { !$0.hasPrefix(prefix) }
    }

    @discardableResult
    private func loadChildren(of path: String, silent: Bool = false) async -> Bool {
        guard let session else { return false }
        loadingChildren.insert(path)
        defer { loadingChildren.remove(path) }
        do {
            let list = try await session.list(path)
            guard self.session === session else { return false }
            children[path] = list
            return true
        } catch {
            guard self.session === session, expanded.contains(path) else { return false }
            expanded.remove(path)
            children[path] = nil
            if silent { return false }
            errorAlert = ErrorAlert(title: String(localized: "Impossibile aprire “\((path as NSString).lastPathComponent)”"),
                                    message: ErrorText.describe(error))
            return false
        }
    }

    /// Rilegge le cartelle aperte con la freccetta (dopo un aggiornamento o una modifica).
    private func reloadExpanded() async {
        let visible = expanded.filter(isVisible)
        children = children.filter { visible.contains($0.key) }
        for path in visible.sorted() {
            guard expanded.contains(path), isVisible(path) else { continue }
            await loadChildren(of: path, silent: true)
        }
    }

    /// Vero se la cartella aperta è davvero mostrata: tutte le cartelle sopra di lei,
    /// fino a quella corrente, sono aperte anch'esse.
    private func isVisible(_ path: String) -> Bool {
        var p = RemoteItem.parent(of: path)
        while p != currentPath {
            guard expanded.contains(p), p != "/" else { return false }
            p = RemoteItem.parent(of: p)
        }
        return true
    }

    private func resetTree() {
        expanded = []
        children = [:]
        loadingChildren = []
    }

    private func updateHistoryFlags() {
        canGoBack = !backStack.isEmpty
        canGoForward = !forwardStack.isEmpty
    }

    private func expandTilde(_ path: String) -> String {
        if path == "~" { return homePath }
        if path.hasPrefix("~/") { return RemoteItem.join(homePath, String(path.dropFirst(2))) }
        if !path.hasPrefix("/") { return RemoteItem.join(currentPath, path) }
        return path
    }

    // MARK: - Apertura

    func open(ids: Set<RemoteItem.ID>) {
        let targets = allLoadedItems.filter { ids.contains($0.id) }
        if targets.count == 1, let item = targets.first, item.isDirectory {
            navigate(to: item.path)
            return
        }
        for item in targets where !item.isDirectory {
            openFile(item)
        }
    }

    func open(_ item: RemoteItem) {
        open(ids: [item.id])
    }

    func openSelection() {
        open(ids: selection)
    }

    /// Scarica il file in una cartella temporanea e lo apre con l'app predefinita.
    func openFile(_ item: RemoteItem) {
        withLocalCopy(of: item) { url in
            NSWorkspace.shared.open(url)
        }
    }

    func quickLookSelection() {
        if quickLookURL != nil {
            quickLookURL = nil
            return
        }
        guard let item = selectedItems.first else { return }
        if item.isDirectory {
            // Per le cartelle mostriamo il pannello informazioni.
            showInspector = true
            return
        }
        withLocalCopy(of: item) { [weak self] url in
            self?.quickLookURL = url
        }
    }

    private func withLocalCopy(of item: RemoteItem, then action: @escaping @MainActor (URL) -> Void) {
        let cacheKey = "\(profile?.id.uuidString ?? ""):\(item.path)"
        if let cached = previewCache[cacheKey], cached.modified == item.modified,
           FileManager.default.fileExists(atPath: cached.url.path) {
            action(cached.url)
            return
        }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FinderSSH", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let local = dir.appendingPathComponent(item.name)
        let large = (item.size ?? 0) > 5_000_000
        runTransfer(name: item.name, direction: .download, total: item.size, localURL: local, visible: large) { session, counter in
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try await session.downloadFile(item.path, to: local, progress: counter)
        } onSuccess: { [weak self] in
            self?.previewCache[cacheKey] = (item.modified, local)
            action(local)
        }
    }

    // MARK: - Download

    func downloadSelection(to directory: URL? = nil) {
        let targets = selectedItems
        guard !targets.isEmpty else { return }
        let dest = directory ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        for item in targets {
            download(item, into: dest)
        }
        showTransfers = true
    }

    func downloadSelectionChoosingFolder() {
        guard !selection.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Scarica qui")
        panel.message = String(localized: "Scegli dove salvare gli elementi selezionati")
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        if panel.runModal() == .OK, let url = panel.url {
            downloadSelection(to: url)
        }
    }

    private func download(_ item: RemoteItem, into directory: URL) {
        let local = Self.uniqueURL(in: directory, name: item.name)
        runTransfer(name: item.name, direction: .download, total: item.isDirectory ? nil : item.size, localURL: local) { session, counter in
            try await session.download(item, to: local, progress: counter)
        }
    }

    static func uniqueURL(in directory: URL, name: String) -> URL {
        var url = directory.appendingPathComponent(name)
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            let candidate = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            url = directory.appendingPathComponent(candidate)
            n += 1
        }
        return url
    }

    /// Cartella temporanea per i file trascinati verso il Finder.
    nonisolated static let dragDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("FinderSSH-drag", isDirectory: true)

    /// Nome suggerito per il trascinamento: per i pacchetti il sistema aggiunge da sé
    /// l'estensione del tipo (AltTab.app diventerebbe AltTab.app.app), quindi va tolta.
    private static func dragName(for item: RemoteItem, type: UTType) -> String {
        let name = item.name as NSString
        guard item.isPackage, let ext = type.preferredFilenameExtension,
              name.pathExtension.lowercased() == ext.lowercased() else { return item.name }
        return name.deletingPathExtension
    }

    /// Fornitore per il trascinamento: verso il Finder scarica file o cartella al momento del rilascio;
    /// dentro Finder SSH consegna solo un segnaposto con il percorso, così l'elemento si sposta
    /// sul server senza scaricarlo (vedi `InternalDragMarker`).
    func dragProvider(for item: RemoteItem) -> NSItemProvider? {
        guard session != nil, let profile else { return nil }
        let drag = InternalDragMarker.issue(profileID: profile.id, paths: [item.path])
        // Cartelle e pacchetti col loro tipo vero (una .app non è una cartella, e il Finder lo controlla);
        // i file con il tipo di Finder SSH, che il Finder accetta come dati generici (certi tipi,
        // come il testo, li rifiuta) e che dentro l'app non si confonde con i file del Finder.
        let type = item.isDirectory ? item.contentType : UTType.finderSSHFile
        let provider = NSItemProvider()
        provider.suggestedName = Self.dragName(for: item, type: type)
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier,
                                            fileOptions: [], visibility: .all) { [weak self] completion in
            // Il file viene chiesto al rilascio: conta dove si trova il puntatore in quel momento.
            let target = InternalDragMarker.windowNumberUnderPointer()
            let progress = Progress(totalUnitCount: 1)
            Task { @MainActor in
                guard let self else {
                    completion(nil, false, CancellationError())
                    return
                }
                if InternalDragMarker.isOwnWindow(target) {
                    do {
                        let marker = try InternalDragMarker.write(drag, named: item.name, in: Self.dragDirectory)
                        progress.completedUnitCount = 1
                        completion(marker, false, nil)
                    } catch {
                        completion(nil, false, error)
                    }
                    return
                }
                self.exportForDrag(item, progress: progress, completion: completion)
            }
            return progress
        }
        return provider
    }

    private func exportForDrag(_ item: RemoteItem, progress: Progress,
                               completion: @escaping (URL?, Bool, Error?) -> Void) {
        let dir = Self.dragDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let local = dir.appendingPathComponent(item.name)
        // Cartelle e file grandi compaiono nei trasferimenti, con avanzamento e annullamento.
        let visible = item.isDirectory || (item.size ?? 0) > 5_000_000
        runTransfer(name: item.name, direction: .download, total: item.isDirectory ? nil : item.size,
                    localURL: nil, visible: visible) { session, counter in
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try await session.download(item, to: local, progress: counter)
        } onSuccess: {
            progress.completedUnitCount = 1
            completion(local, false, nil)
        } onFailure: { error in
            try? FileManager.default.removeItem(at: dir)
            completion(nil, false, error)
        }
        if visible { showTransfers = true }
    }

    /// Elimina i file temporanei dei trascinamenti più vecchi di un giorno.
    static func cleanUpDragDirectory() {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: dragDirectory, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let limit = Date().addingTimeInterval(-86_400)
        for url in entries {
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let date, date < limit { try? fm.removeItem(at: url) }
        }
    }

    // MARK: - Rilascio

    /// Gestisce un rilascio su `directory`: i file del Mac vengono caricati,
    /// gli elementi trascinati da Finder SSH (stesso server) vengono spostati.
    @discardableResult
    func handleDrop(_ payloads: [DropPayload], into directory: String) -> Bool {
        guard isConnected else { return false }
        var urls: [URL] = []
        var remote: [String] = []
        var foreign = false
        for payload in payloads {
            switch payload {
            case .local(let url):
                if url.isFileURL { urls.append(url) }
            case .remote(let drag):
                guard InternalDragMarker.isIssued(drag) else { continue }
                if drag.profileID == profile?.id { remote += drag.paths } else { foreign = true }
            }
        }
        if !remote.isEmpty { move(remote, to: directory) }
        if !urls.isEmpty { upload(urls, to: directory) }
        if foreign && remote.isEmpty && urls.isEmpty {
            errorAlert = ErrorAlert(title: String(localized: "Impossibile copiare tra server diversi"),
                                    message: String(localized: "Trascina prima gli elementi sul Mac, poi da lì su questo server."))
        }
        return !remote.isEmpty || !urls.isEmpty
    }

    /// Sposta elementi sul server dentro `directory` (trascinamento all'interno dell'app).
    func move(_ paths: [String], to directory: String) {
        guard let session else { return }
        let sources = paths.filter { path in
            path != directory && RemoteItem.parent(of: path) != directory && !directory.hasPrefix(path + "/")
        }
        guard !sources.isEmpty else { return }
        Task {
            var failures: [String] = []
            var moved = Set<String>()
            for source in sources {
                let name = (source as NSString).lastPathComponent
                let destination = RemoteItem.join(directory, name)
                if await session.exists(destination) {
                    failures.append(String(localized: "\(name): esiste già un elemento con questo nome in “\((directory as NSString).lastPathComponent)”"))
                    continue
                }
                do {
                    try await session.rename(source, to: destination)
                    renameExpanded(from: source, to: destination)
                    moved.insert(destination)
                } catch {
                    failures.append("\(name): \(ErrorText.describe(error))")
                }
            }
            await load(currentPath, history: .none)
            let loaded = Set(allLoadedItems.map(\.id))
            selection = moved.filter { loaded.contains($0) }
            if !failures.isEmpty {
                errorAlert = ErrorAlert(title: String(localized: "Alcuni elementi non sono stati spostati"),
                                        message: failures.joined(separator: "\n"))
            }
        }
    }

    // MARK: - Upload

    func chooseFilesToUpload() {
        guard isConnected else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Carica")
        panel.message = String(localized: "Scegli i file o le cartelle da caricare in \(currentPath)")
        if panel.runModal() == .OK {
            upload(panel.urls)
        }
    }

    func upload(_ urls: [URL], to directory: String? = nil) {
        guard let session, isConnected, !urls.isEmpty else { return }
        let dir = directory ?? currentPath
        Task {
            // Contenuto della cartella di destinazione, per avvisare se qualcosa verrebbe sostituito.
            let existingItems: [RemoteItem]
            if dir == currentPath {
                existingItems = items
            } else if let known = children[dir] {
                existingItems = known
            } else {
                existingItems = (try? await session.list(dir)) ?? []
            }
            let existing = Set(existingItems.map(\.name))
            let conflicting = urls.map(\.lastPathComponent).filter { existing.contains($0) }
            if !conflicting.isEmpty {
                uploadConflict = UploadConflict(urls: urls, conflicting: conflicting, directory: dir)
                return
            }
            performUpload(urls, to: dir)
        }
    }

    func resolveUploadConflict(replace: Bool) {
        guard let conflict = uploadConflict else { return }
        uploadConflict = nil
        let urls = replace ? conflict.urls : conflict.urls.filter { !conflict.conflicting.contains($0.lastPathComponent) }
        performUpload(urls, to: conflict.directory)
    }

    private func performUpload(_ urls: [URL], to dir: String) {
        guard !urls.isEmpty else { return }
        for url in urls {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            let size = isDir.boolValue ? nil :
                (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { UInt64($0) }
            runTransfer(name: url.lastPathComponent, direction: .upload, total: size, localURL: url) { session, counter in
                try await session.upload(url, toDirectory: dir, progress: counter)
            } onSuccess: { [weak self] in
                guard let self else { return }
                if self.currentPath == dir {
                    self.refresh()
                } else if self.expanded.contains(dir) {
                    Task { await self.loadChildren(of: dir) }
                }
            }
        }
        showTransfers = true
    }

    // MARK: - Trasferimenti

    @discardableResult
    private func runTransfer(
        name: String,
        direction: Transfer.Direction,
        total: UInt64?,
        localURL: URL?,
        visible: Bool = true,
        operation: @escaping @Sendable (SFTPSession, ProgressCounter) async throws -> Void,
        onSuccess: (@MainActor () -> Void)? = nil,
        onFailure: (@MainActor (Error) -> Void)? = nil
    ) -> Transfer {
        let transfer = Transfer(name: name, direction: direction, totalBytes: total, localURL: localURL, isVisible: visible)
        transfers.insert(transfer, at: 0)
        let counter = ProgressCounter { [weak transfer] value in
            Task { @MainActor in
                if transfer?.isRunning == true { transfer?.transferred = value }
            }
        }
        guard let session else {
            transfer.status = .failed(String(localized: "Non connesso"))
            onFailure?(CancellationError())
            return transfer
        }
        transfer.task = Task {
            do {
                try await operation(session, counter)
                transfer.transferred = counter.value
                transfer.status = .completed
                onSuccess?()
            } catch {
                onFailure?(error)
                if Task.isCancelled || error is CancellationError {
                    transfer.status = .cancelled
                } else {
                    transfer.status = .failed(ErrorText.describe(error))
                    if !transfer.isVisible {
                        errorAlert = ErrorAlert(title: String(localized: "Impossibile aprire “\(name)”"),
                                                message: ErrorText.describe(error))
                    }
                }
            }
            if !transfer.isVisible {
                transfers.removeAll { $0.id == transfer.id }
            }
        }
        return transfer
    }

    func clearFinishedTransfers() {
        transfers.removeAll { !$0.isRunning }
    }

    // MARK: - Gestione file

    func beginNewFolder() {
        guard isConnected else { return }
        activeSheet = .newFolder
    }

    func createFolder(named rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        guard let session, !name.isEmpty else { return }
        guard !name.contains("/") else {
            errorAlert = ErrorAlert(title: String(localized: "Nome non valido"), message: String(localized: "Il nome non può contenere “/”."))
            return
        }
        let path = RemoteItem.join(currentPath, name)
        Task {
            do {
                try await session.createDirectory(path)
                if await load(currentPath, history: .none) {
                    selection = [path]
                }
            } catch {
                errorAlert = ErrorAlert(title: String(localized: "Impossibile creare la cartella “\(name)”"),
                                        message: ErrorText.describe(error))
            }
        }
    }

    func beginRename() {
        guard selection.count == 1, let item = selectedItems.first else { return }
        activeSheet = .rename(item)
    }

    func rename(_ item: RemoteItem, to rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespaces)
        guard let session, !name.isEmpty, name != item.name else { return }
        guard !name.contains("/") else {
            errorAlert = ErrorAlert(title: String(localized: "Nome non valido"), message: String(localized: "Il nome non può contenere “/”."))
            return
        }
        let parent = RemoteItem.parent(of: item.path)
        let siblings = parent == currentPath ? items : (children[parent] ?? [])
        if siblings.contains(where: { $0.name == name }) {
            errorAlert = ErrorAlert(title: String(localized: "Il nome “\(name)” è già in uso"),
                                    message: String(localized: "Scegli un nome diverso."))
            return
        }
        let newPath = RemoteItem.join(parent, name)
        Task {
            do {
                try await session.rename(item.path, to: newPath)
                if item.isDirectory { renameExpanded(from: item.path, to: newPath) }
                await load(currentPath, history: .none)
                selection = [newPath]
            } catch {
                errorAlert = ErrorAlert(title: String(localized: "Impossibile rinominare “\(item.name)”"),
                                        message: ErrorText.describe(error))
            }
        }
    }

    /// Una cartella aperta con la freccetta e rinominata resta aperta col nuovo nome.
    private func renameExpanded(from old: String, to new: String) {
        let prefix = old + "/"
        func map(_ p: String) -> String {
            if p == old { return new }
            if p.hasPrefix(prefix) { return new + "/" + p.dropFirst(prefix.count) }
            return p
        }
        expanded = Set(expanded.map(map))
        children = Dictionary(children.map { (map($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
    }

    func beginDelete() {
        let targets = selectedItems
        guard !targets.isEmpty else { return }
        deleteCandidates = targets
    }

    func confirmDelete() {
        let targets = deleteCandidates
        deleteCandidates = []
        guard let session, !targets.isEmpty else { return }
        isLoading = true
        Task {
            var failures: [String] = []
            for item in targets {
                do {
                    try await session.remove(item)
                } catch {
                    failures.append("\(item.name): \(ErrorText.describe(error))")
                }
            }
            for item in targets where item.isDirectory {
                collapse(item.path, recursive: true)
                children[item.path] = nil
            }
            await load(currentPath, history: .none)
            if !failures.isEmpty {
                errorAlert = ErrorAlert(title: String(localized: "Alcuni elementi non sono stati eliminati"),
                                        message: failures.joined(separator: "\n"))
            }
        }
    }

    // MARK: - Varie

    func copyPathOfSelection() {
        let paths = selectedItems.map(\.path)
        let text = paths.isEmpty ? currentPath : paths.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func openInTerminal() {
        openTerminal()
    }

    /// Apre un terminale SSH sul server, già nella cartella indicata (di solito quella aperta).
    /// Usa un file .command, che si apre con il Terminale (o con l'app scelta per questi file).
    func openTerminal(at path: String? = nil) {
        guard isConnected, let profile else { return }
        openTerminal(for: profile, at: path ?? currentPath)
    }

    /// Apre un terminale SSH su una connessione salvata senza aprirla nel file manager:
    /// la shell parte dalla cartella iniziale della connessione, se indicata, altrimenti da quella Inizio.
    func openTerminal(for profile: ConnectionProfile) {
        let initial = profile.initialPath.trimmingCharacters(in: .whitespaces)
        openTerminal(for: profile, at: initial.isEmpty ? nil : initial)
    }

    private func openTerminal(for profile: ConnectionProfile, at directory: String?) {
        guard profile.isValid else {
            errorAlert = ErrorAlert(title: String(localized: "Connessione incompleta"),
                                    message: String(localized: "Indica almeno server, porta e nome utente."))
            return
        }
        terminalCredentialProblem = nil
        let terminal = terminalScript(for: profile, at: directory)
        let safeName = profile.displayName.replacingOccurrences(of: "/", with: "-")
        let folder = directory.map { " – " + ($0 as NSString).lastPathComponent } ?? ""
        let url = Self.terminalDirectory.appendingPathComponent("\(safeName)\(folder).command")
        do {
            try FileManager.default.createDirectory(at: Self.terminalDirectory, withIntermediateDirectories: true)
            if let knownHosts = terminal.knownHosts {
                try knownHosts.content.write(to: knownHosts.url, atomically: true, encoding: .utf8)
            }
            try terminal.script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            NSWorkspace.shared.open(url)
            if let problem = terminalCredentialProblem {
                errorAlert = ErrorAlert(title: String(localized: "La password salvata non è stata passata al Terminale"),
                                        message: String(localized: "ssh la chiederà nel Terminale.\n\n\(problem)"), showsLog: true)
            }
        } catch {
            errorAlert = ErrorAlert(title: String(localized: "Impossibile aprire il Terminale"),
                                    message: error.localizedDescription)
        }
    }

    /// Motivo per cui l'ultimo script del Terminale non ha potuto usare la password salvata.
    private var terminalCredentialProblem: String?

    static let terminalDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("FinderSSH-terminal", isDirectory: true)

    /// Script che apre la shell SSH nella cartella indicata, con le credenziali della connessione:
    /// - password o passphrase salvate nel Portachiavi vengono fornite a `ssh` da Finder SSH stessa
    ///   (vedi `TerminalAskPass`), con un codice monouso;
    /// - la chiave del server già verificata da Finder SSH viene passata a `ssh`, che quindi
    ///   non chiede di confermarla.
    /// `directory` nil: la shell parte dalla cartella Inizio dell'utente.
    func terminalScript(for profile: ConnectionProfile, at directory: String?) -> (script: String, knownHosts: (url: URL, content: String)?) {
        var lines = ["#!/bin/sh", "rm -f \"$0\""]

        // Credenziali salvate.
        let account: String?
        switch profile.auth {
        case .password: account = profile.passwordAccount
        case .privateKey: account = profile.passphraseAccount
        }
        let log = ConnectionLogger(source: profile.displayName)
        if store.profile(id: profile.id) == nil {
            log.info(String(localized: "Terminale: connessione non salvata, ssh chiederà le credenziali nel Terminale."))
        } else if let account, Keychain.get(account) == nil {
            log.info(String(localized: "Terminale: nessuna password o passphrase salvata: se servirà, ssh la chiederà nel Terminale."))
        } else if let account, let executable = Bundle.main.executablePath {
            do {
                let token = try TerminalAskPass.issueToken(for: account)
                lines.append("SSH_ASKPASS=\(Self.shellQuote(executable)) SSH_ASKPASS_REQUIRE=force \(TerminalAskPass.tokenVariable)=\(token)")
                lines.append("export SSH_ASKPASS SSH_ASKPASS_REQUIRE \(TerminalAskPass.tokenVariable)")
                log.info(String(localized: "Terminale: la password salvata verrà passata a ssh con un codice monouso."))
            } catch {
                let reason = error.localizedDescription
                log.error(String(localized: "Terminale: impossibile passare a ssh la password salvata, la chiederà nel Terminale. \(reason)"))
                terminalCredentialProblem = reason
            }
        }

        var args = ["/usr/bin/ssh", "-t"]
        if profile.port != 22 { args += ["-p", String(profile.port)] }
        if profile.auth == .privateKey { args += ["-i", profile.expandedKeyPath] }

        // Chiave del server già verificata.
        var knownHosts: (url: URL, content: String)?
        if let key = KnownHostsStore.shared.lookup(host: profile.trimmedHost, port: profile.port) {
            let hostField = profile.port == 22 ? profile.trimmedHost : "[\(profile.trimmedHost)]:\(profile.port)"
            let url = Self.terminalDirectory.appendingPathComponent(UUID().uuidString + ".known_hosts")
            knownHosts = (url, "\(hostField) \(key)\n")
            args += ["-o", "UserKnownHostsFile=~/.ssh/known_hosts \(url.path)"]
        }

        args.append("\(profile.trimmedUser)@\(profile.trimmedHost)")
        var remote = "exec \"${SHELL:-/bin/sh}\" -l"
        if let directory {
            let missing = String(localized: "Cartella non trovata: \(directory)")
            remote = "cd \(Self.remotePath(directory)) 2>/dev/null || echo \(Self.shellQuote(missing)); " + remote
        }
        args.append(remote)
        lines.append(args.map(Self.shellQuote).joined(separator: " "))
        lines.append("status=$?")
        if let knownHosts { lines.append("rm -f \(Self.shellQuote(knownHosts.url.path))") }
        lines.append("exit $status")
        return (lines.joined(separator: "\n") + "\n", knownHosts)
    }

    /// Percorso per la shell remota: `~` e `~/…` restano espandibili, il resto è tra virgolette.
    private static func remotePath(_ path: String) -> String {
        if path == "~" { return "~" }
        if path.hasPrefix("~/") { return "~/" + shellQuote(String(path.dropFirst(2))) }
        return shellQuote(path)
    }

    static func shellQuote(_ s: String) -> String {
        if !s.isEmpty, s.allSatisfy({ $0.isLetter || $0.isNumber || "@%+=:,./-_".contains($0) }) { return s }
        return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    func toggleBookmarkForCurrentFolder() {
        guard let profile, store.profile(id: profile.id) != nil else { return }
        let path = selectedItems.count == 1 && selectedItems[0].isDirectory ? selectedItems[0].path : currentPath
        store.toggleBookmark(path, profileID: profile.id)
        self.profile = store.profile(id: profile.id)
    }

    func isBookmarked(_ path: String) -> Bool {
        guard let profile, let p = store.profile(id: profile.id) else { return false }
        return p.bookmarks.contains(path)
    }

    var bookmarks: [String] {
        guard let profile else { return [] }
        return store.profile(id: profile.id)?.bookmarks ?? []
    }

    /// Aggiorna il profilo corrente se è stato modificato nel gestore connessioni.
    func profileDidChange() {
        guard let p = profile, p.id != temporaryProfileID else { return }
        if let updated = store.profile(id: p.id) {
            profile = updated
        } else {
            disconnect()
        }
    }
}
