// [Finder SSH] Aggiunta a Citadel 0.12.1: link simbolici via SFTP.
// Citadel conosce già i messaggi LSTAT, READLINK e SYMLINK ma non li espone.

import Foundation
import NIO

extension SFTPClient {
    /// Attributi di un elemento senza seguire i link simbolici (SSH_FXP_LSTAT).
    public func getLinkAttributes(at path: String) async throws -> SFTPFileAttributes {
        let response = try await sendRequest(.lstat(.init(requestId: allocateRequestId(), path: path)))
        switch response {
        case .attributes(let attributes):
            return attributes.attributes
        case .status(let status):
            throw SFTPError.errorStatus(status)
        default:
            throw SFTPError.invalidResponse
        }
    }

    /// Destinazione di un link simbolico, così come è scritta nel link (SSH_FXP_READLINK).
    public func readLink(at path: String) async throws -> String {
        let response = try await sendRequest(.readlink(.init(requestId: allocateRequestId(), path: path)))
        switch response {
        case .name(let name):
            guard let target = name.components.first?.filename else { throw SFTPError.invalidResponse }
            return target
        case .status(let status):
            throw SFTPError.errorStatus(status)
        default:
            throw SFTPError.invalidResponse
        }
    }

    /// Crea in `linkPath` un link simbolico che punta a `target` (SSH_FXP_SYMLINK).
    ///
    /// OpenSSH (e quindi quasi tutti i server) legge gli argomenti in ordine inverso rispetto
    /// alla bozza del protocollo: prima la destinazione, poi il link. Qui si segue OpenSSH.
    public func createSymbolicLink(at linkPath: String, pointingTo target: String) async throws {
        let response = try await sendRequest(.symlink(.init(
            requestId: allocateRequestId(),
            linkPath: target,
            targetPath: linkPath
        )))
        guard case .status(let status) = response else { throw SFTPError.invalidResponse }
        guard status.errorCode == .ok else { throw SFTPError.errorStatus(status) }
    }
}
