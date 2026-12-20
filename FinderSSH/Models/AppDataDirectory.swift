import Foundation

/// Cartella dei dati dell'app: ~/Library/Application Support/FinderSSH
/// (chiavi dei server accettate, codici monouso per il Terminale).
enum AppDataDirectory {
    static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FinderSSH", isDirectory: true)
    }

    /// Crea la cartella se manca. In caso di problemi lancia un errore che spiega la causa.
    static func prepare() throws {
        let fm = FileManager.default
        let path = url.path
        if let destination = try? fm.destinationOfSymbolicLink(atPath: path) {
            let resolved = URL(fileURLWithPath: destination, relativeTo: url.deletingLastPathComponent()).standardizedFileURL.path
            var isDirectory: ObjCBool = false
            if !fm.fileExists(atPath: resolved, isDirectory: &isDirectory) {
                throw Problem(String(localized: "\(path) è un collegamento simbolico a \(resolved), che non esiste. Crea quella cartella oppure elimina il collegamento."))
            }
            if !isDirectory.boolValue {
                throw Problem(String(localized: "\(path) è un collegamento simbolico a \(resolved), che non è una cartella."))
            }
        }
        var isDirectory: ObjCBool = false
        if fm.fileExists(atPath: path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else {
                throw Problem(String(localized: "\(path) esiste ma non è una cartella."))
            }
        } else {
            do {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            } catch {
                throw Problem(String(localized: "Impossibile creare la cartella \(path): \(error.localizedDescription)"))
            }
        }
        guard fm.isWritableFile(atPath: path) else {
            throw Problem(String(localized: "La cartella \(path) non è scrivibile: controlla i permessi."))
        }
    }

    /// Spiega perché non è stato possibile scrivere `file` nella cartella dei dati.
    static func describeWriteFailure(_ file: URL, error: Error) -> String {
        do {
            try prepare()
        } catch {
            return error.localizedDescription
        }
        return String(localized: "Impossibile scrivere \(file.path): \(error.localizedDescription)")
    }

    struct Problem: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }
}
