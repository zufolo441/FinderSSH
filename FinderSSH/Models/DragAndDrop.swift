import AppKit
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// Riferimento a elementi remoti trascinati da una finestra di Finder SSH.
struct InternalDrag: Codable, Sendable {
    let profileID: UUID
    let paths: [String]
    /// Identificativo del trascinamento: si accettano solo quelli avviati da questa app.
    let token: UUID
}

/// Trascinamenti interni (da una finestra di Finder SSH a un'altra, o nella stessa).
///
/// Il passaggio dal trascinamento di SwiftUI agli appunti di sistema conserva una sola
/// rappresentazione: se oltre al file ci fosse il riferimento interno, il Finder riceverebbe
/// solo quello e lo salverebbe come un file di pochi byte al posto dell'app o della cartella.
/// Il trascinamento porta quindi solo il file; se il file viene chiesto con il puntatore sopra
/// una finestra di Finder SSH, invece di scaricarlo si consegna un segnaposto con il riferimento.
enum InternalDragMarker {
    private static let magic = Data("FinderSSH-internal-drag\n".utf8)
    @MainActor private static var issued: [UUID] = []

    /// Registra un nuovo trascinamento avviato da questa app.
    @MainActor static func issue(profileID: UUID, paths: [String]) -> InternalDrag {
        let drag = InternalDrag(profileID: profileID, paths: paths, token: UUID())
        issued.append(drag.token)
        if issued.count > 100 { issued.removeFirst(issued.count - 100) }
        return drag
    }

    @MainActor static func isIssued(_ drag: InternalDrag) -> Bool {
        issued.contains(drag.token)
    }

    /// Numero della finestra (di qualsiasi app) che sta in cima sotto il puntatore.
    static func windowNumberUnderPointer() -> Int {
        NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)
    }

    @MainActor static func isOwnWindow(_ number: Int) -> Bool {
        number > 0 && NSApp.windows.contains { $0.windowNumber == number && $0.isVisible }
    }

    /// Scrive il segnaposto in una cartella temporanea nuova e ne restituisce l'indirizzo.
    static func write(_ drag: InternalDrag, named name: String, in directory: URL) throws -> URL {
        let dir = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try (magic + JSONEncoder().encode(drag)).write(to: url)
        return url
    }

    /// Il riferimento contenuto in `url`, se è un segnaposto.
    static func read(_ url: URL) -> InternalDrag? {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, (values.fileSize ?? .max) < 65_536,
              let data = try? Data(contentsOf: url), data.starts(with: magic) else { return nil }
        return try? JSONDecoder().decode(InternalDrag.self, from: data.dropFirst(magic.count))
    }
}

extension UTType {
    /// Tipo dei file trascinati da Finder SSH (dichiarato in FinderSSH-Info.plist come dati generici):
    /// il Finder li accetta, e dentro l'app non si confondono con i file trascinati dal Finder.
    static let finderSSHFile = UTType(exportedAs: "eu.zacware.finderssh.file")
}

/// Ciò che può essere rilasciato su una finestra: elementi remoti (si spostano sul server)
/// oppure file e cartelle del Mac (si caricano).
enum DropPayload: Transferable {
    case remote(InternalDrag)
    case local(URL)

    static var transferRepresentation: some TransferRepresentation {
        // File e cartelle del Mac: l'indirizzo dell'originale.
        ProxyRepresentation(importing: { (url: URL) in DropPayload.local(url) })
        // Cartelle e pacchetti trascinati da Finder SSH (o da app che li promettono).
        FileRepresentation(importedContentType: .directory, shouldAttemptToOpenInPlace: true) { received in
            try DropPayload(file: received.file, isOriginal: received.isOriginalFile)
        }
        // File trascinati da Finder SSH.
        FileRepresentation(importedContentType: .finderSSHFile, shouldAttemptToOpenInPlace: true) { received in
            try DropPayload(file: received.file, isOriginal: received.isOriginalFile)
        }
    }

    /// Per i rilasci ricevuti direttamente da AppKit (file promessi già scritti in una cartella temporanea).
    static func received(_ file: URL) throws -> DropPayload {
        try DropPayload(file: file, isOriginal: false)
    }

    private init(file: URL, isOriginal: Bool) throws {
        if let drag = InternalDragMarker.read(file) {
            self = .remote(drag)
        } else if isOriginal {
            self = .local(file)
        } else {
            // La copia ricevuta sparisce dopo il rilascio: la si tiene fino alla fine del caricamento.
            let dir = BrowserModel.dragDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let copy = dir.appendingPathComponent(file.lastPathComponent)
            try FileManager.default.copyItem(at: file, to: copy)
            self = .local(copy)
        }
    }
}
