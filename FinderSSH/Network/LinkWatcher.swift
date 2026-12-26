import Foundation
import Network
import Darwin

/// Si accorge quando il Mac perde l'indirizzo locale usato da una connessione (cavo Thunderbolt o di rete
/// staccato, Wi-Fi spento): senza quell'indirizzo la connessione TCP non può più funzionare, ma nessuno la
/// chiude e resterebbe appesa per minuti.
@MainActor
final class LinkWatcher {
    private let localAddress: String
    private let onLost: () -> Void
    private let monitor = NWPathMonitor()
    private var pendingCheck: Task<Void, Never>?
    private var polling: Task<Void, Never>?
    private var fired = false

    /// Tempo concesso per i cambi brevi (es. il Wi-Fi che si riconnette con lo stesso indirizzo).
    private static let grace: Duration = .seconds(4)

    /// `localAddress`: indirizzo locale della connessione; se manca si chiede al sistema quale userebbe per `host`.
    /// Restituisce nil se non si riesce a saperlo.
    init?(localAddress: String?, host: String, port: Int, onLost: @escaping () -> Void) {
        guard let local = localAddress.map(Self.unscoped) ?? Self.localAddress(toward: host, port: port) else { return nil }
        self.localAddress = local
        self.onLost = onLost
        monitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.networkChanged() }
        }
        monitor.start(queue: .main)
        // Gli avvisi di sistema non sempre riguardano le interfacce secondarie (come il cavo Thunderbolt):
        // ricontrolla anche ogni 2 secondi. Legge solo gli indirizzi del Mac, non invia niente in rete.
        polling = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                self?.networkChanged()
            }
        }
    }

    func stop() {
        polling?.cancel()
        polling = nil
        monitor.cancel()
        pendingCheck?.cancel()
        pendingCheck = nil
    }

    private func networkChanged() {
        guard !fired, !Self.ownAddresses().contains(localAddress), pendingCheck == nil else { return }
        pendingCheck = Task { [weak self] in
            try? await Task.sleep(for: Self.grace)
            guard let self, !Task.isCancelled else { return }
            self.pendingCheck = nil
            guard !self.fired, !Self.ownAddresses().contains(self.localAddress) else { return }
            self.fired = true
            self.stop()
            self.onLost()
        }
    }

    // MARK: - Indirizzi

    /// Indirizzo locale che il sistema userebbe per raggiungere host:port. Un socket UDP "connesso" chiede
    /// solo la strada al sistema: non invia niente.
    nonisolated static func localAddress(toward host: String, port: Int) -> String? {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_DGRAM
        var info: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &info) == 0, let first = info else { return nil }
        defer { freeaddrinfo(info) }
        for ai in sequence(first: first, next: { $0.pointee.ai_next }) {
            let fd = socket(ai.pointee.ai_family, SOCK_DGRAM, 0)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            guard connect(fd, ai.pointee.ai_addr, ai.pointee.ai_addrlen) == 0 else { continue }
            var storage = sockaddr_storage()
            var length = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let ok = withUnsafeMutablePointer(to: &storage) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) == 0 }
            }
            if ok, let text = numericHost(&storage, length) { return unscoped(text) }
        }
        return nil
    }

    /// Tutti gli indirizzi IPv4 e IPv6 attualmente assegnati al Mac.
    nonisolated static func ownAddresses() -> Set<String> {
        var result = Set<String>()
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let addr = ptr.pointee.ifa_addr else { continue }
            let family = Int32(addr.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }
            let length = socklen_t(family == AF_INET ? MemoryLayout<sockaddr_in>.size : MemoryLayout<sockaddr_in6>.size)
            var storage = sockaddr_storage()
            withUnsafeMutableBytes(of: &storage) { $0.copyMemory(from: UnsafeRawBufferPointer(start: addr, count: Int(length))) }
            if let text = numericHost(&storage, length) { result.insert(unscoped(text)) }
        }
        return result
    }

    /// Indirizzo senza l'indicazione dell'interfaccia ("fe80::1%bridge0" → "fe80::1").
    nonisolated static func unscoped(_ address: String) -> String {
        address.split(separator: "%", maxSplits: 1).first.map(String.init) ?? address
    }

    private nonisolated static func numericHost(_ storage: inout sockaddr_storage, _ length: socklen_t) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let rc = withUnsafePointer(to: &storage) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getnameinfo($0, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            }
        }
        return rc == 0 ? String(cString: host) : nil
    }
}
