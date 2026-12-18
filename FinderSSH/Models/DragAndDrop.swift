import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// Elementi remoti trascinati all'interno di Finder SSH (dichiarato in FinderSSH-Info.plist).
    static let finderSSHItems = UTType(exportedAs: "eu.zacware.finderssh.items")
}

/// Riferimento a elementi remoti trascinati da una finestra di Finder SSH.
struct InternalDrag: Codable, Transferable {
    let profileID: UUID
    let paths: [String]

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .finderSSHItems)
    }
}

/// Ciò che può essere rilasciato su una finestra: elementi remoti (si spostano sul server)
/// oppure file e cartelle del Mac (si caricano).
enum DropPayload: Transferable {
    case remote(InternalDrag)
    case local(URL)

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (drag: InternalDrag) in DropPayload.remote(drag) })
        ProxyRepresentation(importing: { (url: URL) in DropPayload.local(url) })
    }
}
