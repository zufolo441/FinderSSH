// swift-tools-version:5.9
// Copia di Citadel 0.12.1 inclusa in Finder SSH (vedi ../README.md).
// Rispetto all'originale: solo la libreria (niente esempio né test, quindi niente ColorizeSwift)
// e avvisi del compilatore disattivati.

import PackageDescription

let package = Package(
    name: "Citadel",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "Citadel",
            targets: ["Citadel"]
        ),
    ],
    dependencies: [
        // [Finder SSH] Copia locale con la correzione della rinegoziazione delle chiavi.
        .package(path: "../swift-nio-ssh"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.81.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.0.0"),
        .package(url: "https://github.com/attaswift/BigInt.git", from: "5.2.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.12.3"),
    ],
    targets: [
        .target(
            name: "CCitadelBcrypt",
            cSettings: [.unsafeFlags(["-w"])]
        ),
        .target(
            name: "Citadel",
            dependencies: [
                .target(name: "CCitadelBcrypt"),
                .product(name: "NIOSSH", package: "swift-nio-ssh"),
                .product(name: "NIO", package: "swift-nio"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "_CryptoExtras", package: "swift-crypto"),
                .product(name: "BigInt", package: "BigInt"),
                .product(name: "Logging", package: "swift-log"),
            ],
            // Gli avvisi del codice di Citadel non riguardano Finder SSH (come quando era scaricata).
            swiftSettings: [.unsafeFlags(["-suppress-warnings"])]
        ),
    ]
)
