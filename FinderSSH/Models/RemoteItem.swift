import Foundation
import UniformTypeIdentifiers

/// Un file o una cartella sul server remoto.
struct RemoteItem: Identifiable, Hashable, Sendable {
    enum Kind: Sendable {
        case file, directory, symlink, other
    }

    let name: String
    let path: String
    let kind: Kind
    /// Vero per le cartelle e per i link simbolici che puntano a cartelle.
    var isDirectory: Bool
    let size: UInt64?
    let modified: Date?
    let accessed: Date?
    let permissions: UInt32?
    let owner: String
    let group: String
    var kindDescription: String
    let permissionsString: String

    var id: String { path }
    var isHidden: Bool { name.hasPrefix(".") }
    var isSymlink: Bool { kind == .symlink }

    var sortSize: UInt64 { isDirectory ? 0 : (size ?? 0) }
    var sortDate: Date { modified ?? .distantPast }

    var fileExtension: String { (name as NSString).pathExtension }

    /// Tipo del pacchetto di macOS (app, bundle, documenti a pacchetto), se la cartella lo è:
    /// il Finder lo mostra come un unico elemento.
    var packageType: UTType? { RemoteItem.packageType(name: name, isDirectory: isDirectory) }
    var isPackage: Bool { packageType != nil }
    /// Cartella che si può aprire con la freccetta (i pacchetti no, come nel Finder).
    var isExpandableFolder: Bool { isDirectory && !isPackage }

    var contentType: UTType {
        if isDirectory { return packageType ?? .folder }
        return UTType(filenameExtension: fileExtension) ?? .data
    }

    var sizeDescription: String {
        guard !isDirectory, let size else { return "--" }
        return ByteCountFormatter.string(fromByteCount: Int64(clamping: size), countStyle: .file)
    }

    var octalPermissions: String {
        guard let permissions else { return "--" }
        return String(permissions & 0o7777, radix: 8)
    }

    init(name: String, path: String, kind: Kind, isDirectory: Bool, size: UInt64?, modified: Date?,
         accessed: Date?, permissions: UInt32?, owner: String, group: String) {
        self.name = name
        self.path = path
        self.kind = kind
        self.isDirectory = isDirectory
        self.size = size
        self.modified = modified
        self.accessed = accessed
        self.permissions = permissions
        self.owner = owner
        self.group = group
        self.kindDescription = RemoteItem.describeKind(name: name, kind: kind, isDirectory: isDirectory)
        self.permissionsString = RemoteItem.permissionString(permissions, kind: kind)
    }

    mutating func markAsDirectoryLink(_ isDir: Bool) {
        isDirectory = isDir
        kindDescription = RemoteItem.describeKind(name: name, kind: kind, isDirectory: isDir)
    }

    // MARK: - Helper

    static func kind(fromMode mode: UInt32?) -> Kind {
        guard let mode else { return .file }
        switch mode & 0o170000 {
        case 0o040000: return .directory
        case 0o120000: return .symlink
        case 0o100000: return .file
        default: return .other
        }
    }

    static func isDirectoryMode(_ mode: UInt32?) -> Bool {
        kind(fromMode: mode) == .directory
    }

    static func packageType(name: String, isDirectory: Bool) -> UTType? {
        let ext = (name as NSString).pathExtension
        guard isDirectory, !ext.isEmpty,
              let type = UTType(filenameExtension: ext, conformingTo: .directory),
              type.conforms(to: .package) else { return nil }
        return type
    }

    static func describeKind(name: String, kind: Kind, isDirectory: Bool) -> String {
        if kind != .symlink, let package = packageType(name: name, isDirectory: isDirectory),
           let description = package.localizedDescription {
            return description.capitalizedFirst
        }
        switch kind {
        case .directory:
            return String(localized: "Cartella")
        case .symlink:
            return isDirectory ? String(localized: "Alias di cartella") : String(localized: "Alias")
        case .other:
            return String(localized: "Elemento speciale")
        case .file:
            let ext = (name as NSString).pathExtension
            if ext.isEmpty { return String(localized: "Documento") }
            return UTType(filenameExtension: ext)?.localizedDescription?.capitalizedFirst ?? String(localized: "Documento")
        }
    }

    static func permissionString(_ mode: UInt32?, kind: Kind) -> String {
        guard let mode else { return "--" }
        let typeChar: Character
        switch kind {
        case .directory: typeChar = "d"
        case .symlink: typeChar = "l"
        case .other: typeChar = "-"
        case .file: typeChar = "-"
        }
        var s = String(typeChar)
        let bits: [(UInt32, Character)] = [
            (0o400, "r"), (0o200, "w"), (0o100, "x"),
            (0o040, "r"), (0o020, "w"), (0o010, "x"),
            (0o004, "r"), (0o002, "w"), (0o001, "x"),
        ]
        for (bit, ch) in bits {
            s.append(mode & bit != 0 ? ch : "-")
        }
        return s
    }

    static func join(_ dir: String, _ name: String) -> String {
        if dir == "/" { return "/" + name }
        if dir.hasSuffix("/") { return dir + name }
        return dir + "/" + name
    }

    static func parent(of path: String) -> String {
        guard path != "/" else { return "/" }
        let parent = (path as NSString).deletingLastPathComponent
        return parent.isEmpty ? "/" : parent
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
