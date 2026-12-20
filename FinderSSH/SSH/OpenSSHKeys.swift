import Foundation
import CryptoKit
import CommonCrypto
import _CryptoExtras
import NIOCore
import NIOSSH
#if canImport(CBcrypt)
import CBcrypt
#endif

/// Lettore di chiavi private in formato OpenSSH ("-----BEGIN OPENSSH PRIVATE KEY-----"),
/// comprese quelle protette da passphrase (bcrypt + AES).
/// Supporta Ed25519, ECDSA (P-256/384/521) e RSA; per RSA firma con rsa-sha2-512,
/// l'algoritmo richiesto dai server OpenSSH moderni.
enum OpenSSHKeyParser {
    enum ParseError: Error {
        case invalidFormat
        case unsupportedCipher(String)
        case unsupportedKeyType(String)
    }

    static func load(path: String, passphrase: String?) throws -> NIOSSHPrivateKey {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            throw SessionError.keyFileUnreadable(path)
        }
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.hasPrefix("-----BEGIN OPENSSH PRIVATE KEY-----") else {
            if key.hasPrefix("-----BEGIN") {
                throw SessionError.unsupportedKey(
                    String(localized: "La chiave è in un formato vecchio (PEM). Convertila nel formato OpenSSH con:\nssh-keygen -p -f \(path)"))
            }
            throw SessionError.unsupportedKey(String(localized: "Il file \(path) non sembra una chiave privata OpenSSH."))
        }
        do {
            return try parse(key, passphrase: passphrase)
        } catch let error as SessionError {
            throw error
        } catch ParseError.unsupportedCipher(let cipher) {
            throw SessionError.unsupportedKey(String(localized: "Cifratura della chiave non supportata (\(cipher))."))
        } catch ParseError.unsupportedKeyType(let type) {
            throw SessionError.unsupportedKey(String(localized: "Tipo di chiave non supportato (\(type)). Usa Ed25519, ECDSA o RSA."))
        } catch {
            throw SessionError.unsupportedKey(String(localized: "Chiave privata non valida o danneggiata."))
        }
    }

    static func parse(_ pem: String, passphrase: String?) throws -> NIOSSHPrivateKey {
        let body = pem.components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") }
            .joined()
            .trimmingCharacters(in: .whitespaces)
        guard let data = Data(base64Encoded: body) else { throw ParseError.invalidFormat }

        var r = SSHReader(data)
        let magic = Data("openssh-key-v1\0".utf8)
        guard try r.bytes(magic.count) == magic else { throw ParseError.invalidFormat }
        let cipher = try r.string()
        let kdf = try r.string()
        var kdfOptions = SSHReader(try r.data())
        guard try r.uint32() == 1 else { throw ParseError.invalidFormat } // una sola chiave
        _ = try r.data() // chiave pubblica
        var privateBlob = try r.data()

        if cipher != "none" {
            guard let passphrase, !passphrase.isEmpty else { throw SessionError.passphraseRequired }
            guard kdf == "bcrypt" else { throw ParseError.unsupportedCipher(kdf) }
            let salt = try kdfOptions.data()
            let rounds = try kdfOptions.uint32()
            privateBlob = try decrypt(privateBlob, cipher: cipher, passphrase: passphrase, salt: salt, rounds: rounds)
        }

        var p = SSHReader(privateBlob)
        let check1 = try p.uint32()
        let check2 = try p.uint32()
        guard check1 == check2 else {
            throw cipher == "none" ? ParseError.invalidFormat : SessionError.wrongPassphrase
        }

        let type = try p.string()
        switch type {
        case "ssh-ed25519":
            _ = try p.data() // pubblica
            let secret = try p.data() // seed (32) + pubblica (32)
            guard secret.count == 64 else { throw ParseError.invalidFormat }
            return NIOSSHPrivateKey(ed25519Key: try Curve25519.Signing.PrivateKey(rawRepresentation: secret.prefix(32)))

        case "ecdsa-sha2-nistp256":
            _ = try p.string(); _ = try p.data()
            let d = try p.mpint()
            return NIOSSHPrivateKey(p256Key: try P256.Signing.PrivateKey(rawRepresentation: d.leftPadded(to: 32)))

        case "ecdsa-sha2-nistp384":
            _ = try p.string(); _ = try p.data()
            let d = try p.mpint()
            return NIOSSHPrivateKey(p384Key: try P384.Signing.PrivateKey(rawRepresentation: d.leftPadded(to: 48)))

        case "ecdsa-sha2-nistp521":
            _ = try p.string(); _ = try p.data()
            let d = try p.mpint()
            return NIOSSHPrivateKey(p521Key: try P521.Signing.PrivateKey(rawRepresentation: d.leftPadded(to: 66)))

        case "ssh-rsa":
            let n = try p.mpint()
            let e = try p.mpint()
            let d = try p.mpint()
            _ = try p.mpint() // iqmp
            let pp = try p.mpint()
            let q = try p.mpint()
            let key = try _RSA.Signing.PrivateKey(n: n, e: e, d: d, p: pp, q: q)
            return NIOSSHPrivateKey(custom: RSASHA512PrivateKey(key: key, n: n, e: e))

        default:
            throw ParseError.unsupportedKeyType(type)
        }
    }

    private static func decrypt(_ data: Data, cipher: String, passphrase: String, salt: Data, rounds: UInt32) throws -> Data {
        let keyLength: Int
        let mode: CCMode
        switch cipher {
        case "aes256-ctr": keyLength = 32; mode = CCMode(kCCModeCTR)
        case "aes192-ctr": keyLength = 24; mode = CCMode(kCCModeCTR)
        case "aes128-ctr": keyLength = 16; mode = CCMode(kCCModeCTR)
        case "aes256-cbc": keyLength = 32; mode = CCMode(kCCModeCBC)
        case "aes192-cbc": keyLength = 24; mode = CCMode(kCCModeCBC)
        case "aes128-cbc": keyLength = 16; mode = CCMode(kCCModeCBC)
        default: throw ParseError.unsupportedCipher(cipher)
        }
        let ivLength = kCCBlockSizeAES128
        guard data.count % ivLength == 0 else { throw ParseError.invalidFormat }

        // Derivazione della chiave: bcrypt_pbkdf(passphrase, salt) -> chiave AES + IV.
        var derived = [UInt8](repeating: 0, count: keyLength + ivLength)
        let pass = Array(passphrase.utf8)
        let saltBytes = Array(salt)
        let rc = fssh_bcrypt_pbkdf(pass, pass.count, saltBytes, saltBytes.count, &derived, derived.count, rounds)
        guard rc == 0 else { throw ParseError.invalidFormat }
        let aesKey = Array(derived[0..<keyLength])
        let iv = Array(derived[keyLength...])

        var cryptor: CCCryptorRef?
        var status = CCCryptorCreateWithMode(
            CCOperation(kCCDecrypt), mode, CCAlgorithm(kCCAlgorithmAES), CCPadding(ccNoPadding),
            iv, aesKey, keyLength, nil, 0, 0,
            mode == CCMode(kCCModeCTR) ? CCModeOptions(kCCModeOptionCTR_BE) : 0,
            &cryptor)
        guard status == kCCSuccess, let cryptor else { throw ParseError.invalidFormat }
        defer { CCCryptorRelease(cryptor) }

        let input = Array(data)
        var output = [UInt8](repeating: 0, count: input.count)
        var moved = 0
        status = CCCryptorUpdate(cryptor, input, input.count, &output, output.count, &moved)
        guard status == kCCSuccess, moved == input.count else { throw ParseError.invalidFormat }
        return Data(output)
    }

    /// Vero se la chiave nel file è protetta da passphrase.
    static func isEncrypted(path: String) -> Bool {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        let body = text.components(separatedBy: .newlines).filter { !$0.hasPrefix("-----") }.joined()
        guard let data = Data(base64Encoded: body) else { return false }
        var r = SSHReader(data)
        guard (try? r.bytes(15)) == Data("openssh-key-v1\0".utf8), let cipher = try? r.string() else { return false }
        return cipher != "none"
    }
}

// MARK: - Lettura del formato binario SSH

private struct SSHReader {
    struct EndOfData: Error {}

    private let buffer: Data
    private var offset: Int

    init(_ data: Data) {
        self.buffer = Data(data)
        self.offset = 0
    }

    mutating func bytes(_ count: Int) throws -> Data {
        guard count >= 0, offset + count <= buffer.count else { throw EndOfData() }
        defer { offset += count }
        return buffer.subdata(in: offset..<(offset + count))
    }

    mutating func uint32() throws -> UInt32 {
        let b = try bytes(4)
        return b.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    mutating func data() throws -> Data {
        try bytes(Int(try uint32()))
    }

    mutating func string() throws -> String {
        String(decoding: try data(), as: UTF8.self)
    }

    /// mpint senza il byte 0x00 iniziale di segno.
    mutating func mpint() throws -> Data {
        let d = try data()
        return Data(d.drop(while: { $0 == 0 }))
    }
}

private extension Data {
    func leftPadded(to length: Int) -> Data {
        count >= length ? suffix(length) : Data(repeating: 0, count: length - count) + self
    }

    /// Codifica mpint SSH (big-endian, con 0x00 se il bit alto è impostato).
    var sshMPInt: Data {
        let trimmed = Data(drop(while: { $0 == 0 }))
        if let first = trimmed.first, first & 0x80 != 0 { return Data([0]) + trimmed }
        return trimmed
    }
}

// MARK: - RSA con firma rsa-sha2-512 (RFC 8332)

/// Chiave pubblica RSA presentata come algoritmo "rsa-sha2-512".
///
/// Nel protocollo SSH il nome dell'algoritmo nella richiesta di autenticazione deve essere
/// "rsa-sha2-512", mentre il blob della chiave deve iniziare con "ssh-rsa". NIOSSH usa lo stesso
/// prefisso per entrambi, quindi `write(to:)` sostituisce il prefisso appena scritto con "ssh-rsa".
struct RSASHA512PublicKey: NIOSSHPublicKeyProtocol {
    static let publicKeyPrefix = "rsa-sha2-512"
    static let blobPrefix = "ssh-rsa"

    let n: Data
    let e: Data

    var rawRepresentation: Data { e.sshMPInt + n.sshMPInt }

    func isValidSignature<D: DataProtocol>(_ signature: NIOSSHSignatureProtocol, for data: D) -> Bool {
        false // usata solo lato client per firmare, mai per verificare
    }

    func write(to buffer: inout ByteBuffer) -> Int {
        // Torna indietro sul prefisso "rsa-sha2-512" scritto da NIOSSH e scrivi "ssh-rsa".
        let writtenPrefix = 4 + Self.publicKeyPrefix.utf8.count
        buffer.moveWriterIndex(to: buffer.writerIndex - writtenPrefix)
        var written = 0
        for field in [Data(Self.blobPrefix.utf8), e.sshMPInt, n.sshMPInt] {
            written += buffer.writeInteger(UInt32(field.count))
            written += buffer.writeBytes(field)
        }
        // NIOSSH somma già la lunghezza del prefisso che ha scritto: restituiamo la differenza.
        return written - writtenPrefix
    }

    static func read(from buffer: inout ByteBuffer) throws -> RSASHA512PublicKey {
        throw OpenSSHKeyParser.ParseError.invalidFormat
    }
}

struct RSASHA512Signature: NIOSSHSignatureProtocol {
    static let signaturePrefix = "rsa-sha2-512"
    let rawRepresentation: Data

    func write(to buffer: inout ByteBuffer) -> Int {
        buffer.writeInteger(UInt32(rawRepresentation.count)) + buffer.writeBytes(rawRepresentation)
    }

    static func read(from buffer: inout ByteBuffer) throws -> RSASHA512Signature {
        guard let length = buffer.readInteger(as: UInt32.self),
              let bytes = buffer.readBytes(length: Int(length)) else {
            throw OpenSSHKeyParser.ParseError.invalidFormat
        }
        return RSASHA512Signature(rawRepresentation: Data(bytes))
    }
}

final class RSASHA512PrivateKey: NIOSSHPrivateKeyProtocol {
    static let keyPrefix = "rsa-sha2-512"

    private let key: _RSA.Signing.PrivateKey
    private let pub: RSASHA512PublicKey

    init(key: _RSA.Signing.PrivateKey, n: Data, e: Data) {
        self.key = key
        self.pub = RSASHA512PublicKey(n: n, e: e)
    }

    var publicKey: NIOSSHPublicKeyProtocol { pub }

    func signature<D: DataProtocol>(for data: D) throws -> NIOSSHSignatureProtocol {
        let digest = SHA512.hash(data: Data(data))
        let sig = try key.signature(for: digest, padding: .insecurePKCS1v1_5)
        return RSASHA512Signature(rawRepresentation: sig.rawRepresentation)
    }
}

// MARK: - Delegato di autenticazione con chiave

/// Offre una sola volta la chiave privata al server.
final class PrivateKeyAuthDelegate: NIOSSHClientUserAuthenticationDelegate, @unchecked Sendable {
    private let username: String
    private let key: NIOSSHPrivateKey
    private let log: ConnectionLogger
    private var offered = false

    init(username: String, key: NIOSSHPrivateKey, log: ConnectionLogger) {
        self.username = username
        self.key = key
        self.log = log
    }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        guard availableMethods.contains(.publicKey) else {
            log.error(String(localized: "Il server non accetta le chiavi SSH (metodi riconosciuti: \(availableMethods.names))."))
            nextChallengePromise.fail(MethodNotAccepted())
            return
        }
        guard !offered else {
            log.error(String(localized: "Il server ha rifiutato la chiave SSH: probabilmente non è tra le chiavi autorizzate (authorized_keys) per questo utente."))
            nextChallengePromise.fail(PublicKeyRejected())
            return
        }
        offered = true
        log.info(String(localized: "Invio della chiave SSH al server…"))
        nextChallengePromise.succeed(NIOSSHUserAuthenticationOffer(
            username: username, serviceName: "", offer: .privateKey(.init(privateKey: key))))
    }
}

/// Autenticazione con password: distingue la password sbagliata dal server che non accetta il metodo "password".
final class PasswordAuthDelegate: NIOSSHClientUserAuthenticationDelegate, @unchecked Sendable {
    private let username: String
    private let password: String
    private let log: ConnectionLogger
    private var offered = false

    init(username: String, password: String, log: ConnectionLogger) {
        self.username = username
        self.password = password
        self.log = log
    }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        guard availableMethods.contains(.password) else {
            log.error(String(localized: "Il server non accetta il metodo “password” (metodi riconosciuti: \(availableMethods.names))."))
            nextChallengePromise.fail(MethodNotAccepted())
            return
        }
        guard !offered else {
            log.error(String(localized: "Il server ha rifiutato la password."))
            nextChallengePromise.fail(PasswordRejected())
            return
        }
        offered = true
        log.info(String(localized: "Invio della password al server…"))
        nextChallengePromise.succeed(NIOSSHUserAuthenticationOffer(
            username: username, serviceName: "", offer: .password(.init(password: password))))
    }
}

struct PublicKeyRejected: Error {}
struct PasswordRejected: Error {}
/// Il server non accetta il metodo di autenticazione della connessione.
struct MethodNotAccepted: Error {}

extension NIOSSHAvailableUserAuthenticationMethods {
    var names: String {
        var list: [String] = []
        if contains(.publicKey) { list.append("publickey") }
        if contains(.password) { list.append("password") }
        if contains(.hostBased) { list.append("hostbased") }
        return list.isEmpty ? String(localized: "nessuno") : list.joined(separator: ", ")
    }
}
