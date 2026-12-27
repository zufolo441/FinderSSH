import Foundation
import Network
import Darwin

/// Un server SSH trovato in rete.
struct DiscoveredServer: Identifiable, Hashable, Sendable {
    /// Indirizzo IP (o nome del servizio Bonjour finché non è risolto).
    let address: String
    let port: Int
    /// Nome annunciato con Bonjour (es. "Mac mini di Anna").
    var name: String?
    /// Nome ottenuto dal DNS inverso (es. "nas.casa.lan").
    var dnsName: String?
    /// Prima riga inviata dal server, es. "SSH-2.0-OpenSSH_9.6p1 Ubuntu-3ubuntu13".
    var banner: String?
    /// Trovato tramite Bonjour (il server si annuncia da solo).
    var viaBonjour = false
    /// È questo Mac.
    var isThisMac = false
    /// Interfaccia del collegamento diretto su cui è stato trovato (es. "bridge0" per Thunderbolt), se c'è.
    var linkInterface: String?

    var id: String { "\(address):\(port)" }

    /// Raggiunto con un cavo Thunderbolt tra due Mac (rete "Bridge Thunderbolt").
    var isThunderbolt: Bool { linkInterface?.hasPrefix("bridge") ?? false }

    private var trimmedDNSName: String? {
        guard var n = dnsName, !n.isEmpty else { return nil }
        if n.hasSuffix(".") { n.removeLast() }
        return n
    }

    var displayName: String {
        if let name, !name.isEmpty { return name }
        if var n = trimmedDNSName {
            if n.hasSuffix(".local") { n.removeLast(6) }
            return n
        }
        return address
    }

    /// Nome da usare per collegarsi: il nome DNS se c'è (resta valido se l'IP cambia), altrimenti l'IP.
    /// Via Thunderbolt sempre l'IP: il nome porterebbe anche sul Wi-Fi o sulla rete cablata.
    var connectHost: String { isThunderbolt ? address : (trimmedDNSName ?? address) }

    /// Descrizione breve del software del server, es. "OpenSSH 9.6 · Ubuntu".
    var softwareDescription: String? {
        guard let banner, banner.hasPrefix("SSH-") else { return nil }
        let parts = banner.split(separator: "-", maxSplits: 2).map(String.init)
        guard parts.count == 3 else { return banner }
        let words = parts[2].split(separator: " ").map(String.init)
        var software = words.first ?? ""
        software = software.replacingOccurrences(of: "_", with: " ")
        if let range = software.range(of: #"p\d+$"#, options: .regularExpression) { software.removeSubrange(range) }
        let os = words.dropFirst().first.map { String($0.split(separator: "-").first ?? Substring($0)) }
        return [software, os].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Un intervallo di indirizzi IPv4 da esplorare.
struct IPv4Range: Hashable, Sendable {
    let first: UInt32
    let last: UInt32

    var count: Int { Int(last - first) + 1 }

    /// Massimo numero di indirizzi esplorabili in una subnet aggiunta a mano (/20).
    static let maxHosts = 4096

    /// Interpreta "192.168.2.0/24", "10.0.0.10-10.0.0.40", "10.0.0.10-40" o un singolo indirizzo.
    init?(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        if let slash = t.firstIndex(of: "/") {
            guard let base = Self.parse(String(t[..<slash])), let bits = Int(t[t.index(after: slash)...]),
                  (0...32).contains(bits) else { return nil }
            let mask: UInt32 = bits == 0 ? 0 : ~UInt32(0) << (32 - bits)
            let network = base & mask
            let broadcast = network | ~mask
            if bits >= 31 {
                self.init(first: network, last: broadcast)
            } else {
                self.init(first: network + 1, last: broadcast - 1)
            }
        } else if let dash = t.firstIndex(of: "-") {
            guard let a = Self.parse(String(t[..<dash])) else { return nil }
            let rest = String(t[t.index(after: dash)...]).trimmingCharacters(in: .whitespaces)
            let b: UInt32
            if let full = Self.parse(rest) {
                b = full
            } else if let lastOctet = UInt32(rest), lastOctet <= 255 {
                b = (a & 0xFFFF_FF00) | lastOctet
            } else {
                return nil
            }
            guard b >= a else { return nil }
            self.init(first: a, last: b)
        } else {
            guard let a = Self.parse(t) else { return nil }
            self.init(first: a, last: a)
        }
    }

    init(first: UInt32, last: UInt32) {
        self.first = first
        self.last = last
    }

    var addresses: [String] {
        (first...last).map(Self.format)
    }

    static func parse(_ s: String) -> UInt32? {
        var addr = in_addr()
        guard inet_pton(AF_INET, s.trimmingCharacters(in: .whitespaces), &addr) == 1 else { return nil }
        return UInt32(bigEndian: addr.s_addr)
    }

    static func format(_ v: UInt32) -> String {
        "\(v >> 24 & 0xFF).\(v >> 16 & 0xFF).\(v >> 8 & 0xFF).\(v & 0xFF)"
    }
}

/// Cerca i server SSH nella rete: quelli che si annunciano con Bonjour e quelli che rispondono
/// sulla porta 22 nelle subnet del Mac e in quelle aggiunte dall'utente.
@MainActor
final class NetworkScanner: ObservableObject {
    static let shared = NetworkScanner()

    @Published private(set) var servers: [DiscoveredServer] = []
    @Published private(set) var isScanning = false
    /// Subnet aggiuntive scelte dall'utente (es. "10.0.5.0/24").
    @Published var extraSubnets: [String] {
        didSet { UserDefaults.standard.set(extraSubnets, forKey: "extraSubnets") }
    }

    private var browsers: [NWBrowser] = []
    private var scanTask: Task<Void, Never>?
    private var started = false
    private let defaultPort = 22

    private init() {
        extraSubnets = UserDefaults.standard.stringArray(forKey: "extraSubnets") ?? []
    }

    /// Avvia la ricerca la prima volta che serve (Bonjour resta attivo, la scansione si ripete con `rescan`).
    func startIfNeeded() {
        guard !started else { return }
        started = true
        if ProcessInfo.processInfo.environment["FSSH_NO_NETWORK_SCAN"] != nil { return }
        startBonjour()
        rescan()
    }

    // MARK: - Subnet

    /// Subnet IPv4 delle interfacce attive del Mac. Le reti molto grandi vengono limitate
    /// alla /24 che contiene l'indirizzo del Mac.
    nonisolated static func localSubnets() -> [(name: String, range: IPv4Range, own: UInt32)] {
        var result: [(String, IPv4Range, UInt32)] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0, flags & IFF_POINTOPOINT == 0,
                  let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  let maskPtr = ifa.ifa_netmask else { continue }
            let ip = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            var mask = maskPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            // Indirizzi link-local (169.254.x.x): nessuna rete vera.
            if ip >> 16 == 0xA9FE { continue }
            if mask.nonzeroBitCount < 22 { mask = 0xFFFF_FF00 }
            let network = ip & mask
            let broadcast = network | ~mask
            guard broadcast > network + 1 else { continue }
            let name = String(cString: ifa.ifa_name)
            result.append((name, IPv4Range(first: network + 1, last: broadcast - 1), ip))
        }
        return result
    }

    /// Tutti gli indirizzi IPv4 di questo Mac, compresi quelli 169.254.x.x (es. sul cavo Thunderbolt).
    nonisolated static func ownAddresses() -> Set<UInt32> {
        var result = Set<UInt32>()
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let addr = ptr.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            result.insert(addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
            })
        }
        return result
    }

    /// Descrizione delle subnet del Mac, es. "192.168.1.0/24".
    var localSubnetDescriptions: [String] {
        Self.localSubnets().map { s in
            let bits = 32 - Int(log2(Double(s.range.count + 2)))
            return "\(IPv4Range.format(s.range.first - 1))/\(bits)"
        }
    }

    func addSubnet(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard let range = IPv4Range(t), range.count <= IPv4Range.maxHosts else { return false }
        if !extraSubnets.contains(t) { extraSubnets.append(t) }
        scan(ranges: [range], port: defaultPort, replacing: false)
        return true
    }

    func removeSubnet(_ text: String) {
        extraSubnets.removeAll { $0 == text }
        rescan()
    }

    // MARK: - Scansione

    func rescan() {
        let locals = Self.localSubnets()
        let own = Set(locals.map(\.own))
        var ranges = locals.map(\.range)
        ranges += extraSubnets.compactMap(IPv4Range.init).filter { $0.count <= IPv4Range.maxHosts }
        // Mantieni i server Bonjour, rifai il resto.
        servers.removeAll { !$0.viaBonjour }
        scan(ranges: ranges, port: defaultPort, replacing: true, ownAddresses: own)
    }

    /// Esplora gli intervalli indicati; `port` diversa da 22 serve per le prove.
    func scan(ranges: [IPv4Range], port: Int, replacing: Bool, ownAddresses: Set<UInt32> = []) {
        if replacing { scanTask?.cancel() }
        let previous = replacing ? nil : scanTask
        let addresses = Array(Set(ranges.flatMap(\.addresses))).sorted {
            (IPv4Range.parse($0) ?? 0) < (IPv4Range.parse($1) ?? 0)
        }
        isScanning = true
        scanTask = Task { [weak self] in
            await previous?.value
            await withTaskGroup(of: DiscoveredServer?.self) { group in
                var iterator = addresses.makeIterator()
                var inFlight = 0
                func addNext() -> Bool {
                    guard let address = iterator.next() else { return false }
                    group.addTask {
                        guard let banner = await Probe.ssh(host: address, port: port) else { return nil }
                        var server = DiscoveredServer(address: address, port: port, banner: banner)
                        server.isThisMac = IPv4Range.parse(address).map(ownAddresses.contains) ?? false
                        server.dnsName = await Probe.reverseName(address)
                        return server
                    }
                    return true
                }
                while inFlight < 96, addNext() { inFlight += 1 }
                while let result = await group.next() {
                    if Task.isCancelled { group.cancelAll(); break }
                    if let result { self?.add(result) }
                    if !addNext() { inFlight -= 1 }
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.isScanning = false
        }
    }

    private func add(_ server: DiscoveredServer) {
        if let i = servers.firstIndex(where: { $0.address == server.address && $0.port == server.port }) {
            // Già trovato con Bonjour: aggiungi solo ciò che manca.
            if servers[i].banner == nil { servers[i].banner = server.banner }
            if servers[i].dnsName == nil { servers[i].dnsName = server.dnsName }
            servers[i].isThisMac = servers[i].isThisMac || server.isThisMac
            return
        }
        servers.append(server)
        sort()
    }

    private func sort() {
        servers.sort {
            if $0.isThisMac != $1.isThisMac { return !$0.isThisMac }
            return $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
    }

    // MARK: - Bonjour

    /// Ultimi risultati di ciascun browser Bonjour (per tipo di servizio).
    private var bonjourResults: [String: Set<NWBrowser.Result>] = [:]

    private func startBonjour() {
        for type in ["_ssh._tcp", "_sftp-ssh._tcp"] {
            let browser = NWBrowser(for: .bonjour(type: type, domain: "local."), using: .tcp)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                Task { @MainActor in self?.bonjourChanged(type: type, results: results) }
            }
            browser.start(queue: .main)
            browsers.append(browser)
        }
    }

    private static func isBridge(_ interface: NWInterface) -> Bool { interface.name.hasPrefix("bridge") }

    private func bonjourChanged(type: String, results: Set<NWBrowser.Result>) {
        bonjourResults[type] = results
        // Un Mac collegato via Thunderbolt compare su "bridgeN": quando il cavo si stacca la voce sparisce.
        var linked = Set<String>()
        for result in bonjourResults.values.joined() {
            guard case .service(let name, _, _, _) = result.endpoint else { continue }
            for interface in result.interfaces where Self.isBridge(interface) { linked.insert("\(name)|\(interface.name)") }
        }
        servers.removeAll { server in
            guard server.viaBonjour, let link = server.linkInterface else { return false }
            return !linked.contains("\(server.name ?? "")|\(link)")
        }
        resolve(Array(results))
    }

    private func resolve(_ results: [NWBrowser.Result]) {
        for result in results {
            guard case .service(let name, _, _, _) = result.endpoint else { continue }
            let bridges = result.interfaces.filter(Self.isBridge)
            // Una voce per il collegamento Thunderbolt, risolta proprio su quell'interfaccia…
            for bridge in bridges where !servers.contains(where: { $0.viaBonjour && $0.name == name && $0.linkInterface == bridge.name }) {
                resolve(result.endpoint, name: name, through: bridge)
            }
            // …e una per la rete normale, se il Mac si annuncia anche lì.
            let others = result.interfaces.filter { !Self.isBridge($0) }
            if (others.isEmpty && !bridges.isEmpty)
                || servers.contains(where: { $0.viaBonjour && $0.name == name && $0.linkInterface == nil }) { continue }
            resolve(result.endpoint, name: name, avoiding: bridges)
        }
    }

    /// Risoluzioni via cavo in corso ("nome|interfaccia"), per non avviarne due uguali.
    private var linkResolutions = Set<String>()

    /// Il Mac annunciato è ancora visto su quell'interfaccia?
    private func isAnnounced(_ name: String, on link: String) -> Bool {
        bonjourResults.values.joined().contains { result in
            guard case .service(let n, _, _, _) = result.endpoint, n == name else { return false }
            return result.interfaces.contains { $0.name == link }
        }
    }

    private func resolve(_ endpoint: NWEndpoint, name: String, through link: NWInterface? = nil,
                         avoiding: [NWInterface] = []) {
        let key = link.map { "\(name)|\($0.name)" }
        if let key {
            guard !linkResolutions.contains(key) else { return }
            linkResolutions.insert(key)
        }
        Task { [weak self] in
            var found = await Probe.resolve(endpoint, through: link, avoiding: avoiding)
            // Appena collegato il cavo, Bonjour vede subito l'altro Mac, ma l'indirizzo 169.254.x.x sul cavo
            // arriva solo dopo 10-20 secondi: finché il Mac resta annunciato lì, riprova per un minuto.
            if let link {
                var attempts = 0
                while found == nil, attempts < 12 {
                    attempts += 1
                    try? await Task.sleep(for: .seconds(5))
                    guard let self, self.isAnnounced(name, on: link.name) else { break }
                    found = await Probe.resolve(endpoint, through: link)
                }
            }
            if let key { self?.linkResolutions.remove(key) }
            guard let found, let self else { return }
            if let link, !self.isAnnounced(name, on: link.name) { return }
            let own = Self.ownAddresses()
            var server = DiscoveredServer(address: found.address, port: found.port, name: name,
                                          banner: found.banner, viaBonjour: true)
            server.linkInterface = link?.name
            server.isThisMac = IPv4Range.parse(found.address).map(own.contains) ?? false
            // Questo Mac vede il proprio annuncio anche sul cavo Thunderbolt: non serve elencarlo lì.
            if link != nil && server.isThisMac { return }
            if link == nil { server.dnsName = await Probe.reverseName(found.address) }
            if let i = self.servers.firstIndex(where: { $0.address == found.address && $0.port == found.port }) {
                // Trovato prima dalla scansione: il nome Bonjour è più leggibile.
                server.banner = server.banner ?? self.servers[i].banner
                server.dnsName = server.dnsName ?? self.servers[i].dnsName
                self.servers[i] = server
            } else if !self.servers.contains(where: { $0.viaBonjour && $0.name == name && $0.linkInterface == link?.name }) {
                self.servers.append(server)
            }
            self.sort()
        }
    }
}

/// Sonde di rete: connessione TCP con lettura del saluto SSH, risoluzione Bonjour, DNS inverso.
enum Probe {
    /// Si collega a host:port e restituisce il saluto SSH, oppure nil se non è un server SSH.
    static func ssh(host: String, port: Int, timeout: TimeInterval = 1.2) async -> String? {
        guard let p = NWEndpoint.Port(rawValue: UInt16(port)) else { return nil }
        return await banner(of: .hostPort(host: NWEndpoint.Host(host), port: p), timeout: timeout)?.banner
    }

    /// Vero se su host:5900 risponde Condivisione schermo (o un altro server VNC): il saluto inizia con "RFB ".
    static func screenSharing(host: String, timeout: TimeInterval = 2) async -> Bool {
        await banner(of: .hostPort(host: NWEndpoint.Host(host), port: 5900), timeout: timeout, prefix: "RFB ") != nil
    }

    /// Vero se host:port accetta connessioni TCP (per servizi che non mandano un saluto, come SMB).
    static func isOpen(host: String, port: Int, timeout: TimeInterval = 2) async -> Bool {
        guard let p = NWEndpoint.Port(rawValue: UInt16(port)) else { return false }
        let connection = NWConnection(to: .hostPort(host: NWEndpoint.Host(host), port: p), using: .tcp)
        let once = Once<Bool>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                once.continuation = continuation
                let queue = DispatchQueue(label: "Probe.isOpen")
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        once.finish(true)
                        connection.cancel()
                    case .failed, .cancelled, .waiting:
                        once.finish(false)
                        connection.cancel()
                    default:
                        break
                    }
                }
                connection.start(queue: queue)
                queue.asyncAfter(deadline: .now() + timeout) {
                    once.finish(false)
                    connection.cancel()
                }
            }
        } onCancel: {
            connection.cancel()
            once.finish(false)
        }
    }

    /// Risolve un servizio Bonjour in indirizzo IPv4 e porta, leggendo anche il saluto SSH.
    /// `link`: risolvi solo attraverso quell'interfaccia; `avoiding`: interfacce da non usare.
    static func resolve(_ endpoint: NWEndpoint, through link: NWInterface? = nil, avoiding: [NWInterface] = [])
        async -> (address: String, port: Int, banner: String?)? {
        guard let result = await banner(of: endpoint, timeout: 4, ipv4Only: true, through: link, avoiding: avoiding),
              let remote = result.remote, case .hostPort(let host, let port) = remote else { return nil }
        var address = "\(host)"
        if let percent = address.firstIndex(of: "%") { address = String(address[..<percent]) }
        return (address, Int(port.rawValue), result.banner)
    }

    private static func banner(of endpoint: NWEndpoint, timeout: TimeInterval, ipv4Only: Bool = false,
                               through link: NWInterface? = nil, avoiding: [NWInterface] = [],
                               prefix: String = "SSH-")
        async -> (banner: String?, remote: NWEndpoint?)? {
        let parameters = NWParameters.tcp
        parameters.requiredInterface = link
        if !avoiding.isEmpty { parameters.prohibitedInterfaces = avoiding }
        if ipv4Only, let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let connection = NWConnection(to: endpoint, using: parameters)
        let once = Once<(banner: String?, remote: NWEndpoint?)?>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                once.continuation = continuation
                let queue = DispatchQueue(label: "Probe")
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        let remote = connection.currentPath?.remoteEndpoint
                        connection.receive(minimumIncompleteLength: 1, maximumLength: 255) { data, _, _, _ in
                            let text = data.map { String(decoding: $0, as: UTF8.self) }?
                                .components(separatedBy: .newlines).first?
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            if let text, text.hasPrefix(prefix) {
                                once.finish((text, remote))
                            } else {
                                once.finish(nil)
                            }
                            connection.cancel()
                        }
                    case .failed, .cancelled:
                        once.finish(nil)
                    case .waiting:
                        // Host irraggiungibile o porta chiusa: inutile attendere.
                        once.finish(nil)
                        connection.cancel()
                    default:
                        break
                    }
                }
                connection.start(queue: queue)
                queue.asyncAfter(deadline: .now() + timeout) {
                    once.finish(nil)
                    connection.cancel()
                }
            }
        } onCancel: {
            connection.cancel()
            once.finish(nil)
        }
    }

    /// Nome DNS inverso di un indirizzo, se esiste.
    static func reverseName(_ address: String) async -> String? {
        await Task.detached {
            var sin = sockaddr_in()
            sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            sin.sin_family = sa_family_t(AF_INET)
            guard inet_pton(AF_INET, address, &sin.sin_addr) == 1 else { return nil }
            let length = socklen_t(sin.sin_len)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let rc = withUnsafePointer(to: &sin) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    getnameinfo($0, length, &host, socklen_t(host.count), nil, 0, NI_NAMEREQD)
                }
            }
            guard rc == 0 else { return nil }
            var name = String(cString: host)
            if name.hasSuffix(".") { name.removeLast() }
            guard name != address, name.lowercased() != "localhost" else { return nil }
            // Il nome vale solo se rimanda allo stesso indirizzo IPv4 (altrimenti ci si collegherebbe altrove).
            var hints = addrinfo()
            hints.ai_family = AF_INET
            hints.ai_socktype = SOCK_STREAM
            var info: UnsafeMutablePointer<addrinfo>?
            guard getaddrinfo(name, nil, &hints, &info) == 0, let first = info else { return nil }
            defer { freeaddrinfo(info) }
            for ai in sequence(first: first, next: { $0.pointee.ai_next }) {
                guard let sa = ai.pointee.ai_addr else { continue }
                let v4 = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                var addr = v4
                if inet_ntop(AF_INET, &addr, &buffer, socklen_t(buffer.count)) != nil,
                   String(cString: buffer) == address {
                    return name
                }
            }
            return nil
        }.value
    }
}

/// Completa una continuation una sola volta, da qualunque thread.
private final class Once<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    var continuation: CheckedContinuation<T, Never>?

    func finish(_ value: T) {
        lock.lock()
        defer { lock.unlock() }
        guard !done, let continuation else { return }
        done = true
        self.continuation = nil
        continuation.resume(returning: value)
    }
}
