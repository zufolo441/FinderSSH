# Vendor

## Citadel

`Vendor/Citadel` is a copy of [Citadel](https://github.com/orlandos-nl/Citadel) **0.12.1**
(tag `0.12.1`, commit `ae8562f895de06ccb86fdb1cbb65fd99c8976e12`, MIT license, see `Citadel/LICENSE`),
used by Finder SSH as a local Swift package instead of the downloaded one.

It is included because Finder SSH needs SFTP symbolic links (to copy macOS apps and frameworks
correctly), which Citadel 0.12.1 doesn't expose.

### Changes from the original

Every change is marked with `[Finder SSH]` in the source.

1. **New file** `Sources/Citadel/SFTP/Client/SFTPClient+Links.swift`: public
   `getLinkAttributes(at:)` (LSTAT), `readLink(at:)` (READLINK) and `createSymbolicLink(at:pointingTo:)` (SYMLINK).
2. `Sources/Citadel/SFTP/SFTPMessage.swift`: the `SFTPRequest` enum gets the `lstat`, `readlink` and `symlink`
   cases (and the matching lines in its three `switch` statements).
3. `Sources/Citadel/SFTP/SFTPSerializer.swift`: bug fix, READLINK was sent with the SYMLINK message id.
4. `Sources/Citadel/SFTP/Client/SFTPClient.swift`: the SFTP handlers are added one at a time with their static
   types instead of `addHandlers(...)`, which crashed on macOS 14 (run-time cast of `ByteToMessageHandler`,
   whose generic parameter is `~Copyable`, fails on the macOS 14 Swift runtime).
5. `Sources/Citadel/Client.swift`: public `localIPAddress` (local address of the TCP connection), used to notice
   when the Mac loses the network the connection runs on.
6. `Package.swift`: library only (no example, tests or ColorizeSwift dependency); compiler warnings
   of Citadel's own code are turned off.

`README.md` and `LICENSE` are the original ones.

### Updating Citadel

1. Replace `Sources/` with the `Sources/Citadel` and `Sources/CCitadelBcrypt` folders of the new version.
2. Copy `SFTPClient+Links.swift` back and redo changes 2–5 (if still needed).
3. Compare the new upstream `Package.swift` with ours (dependencies and versions, keeping swift-nio-ssh
   as `.package(path: "../swift-nio-ssh")`) and update the version above.
4. Build, then test copying an app with frameworks in both directions (`codesign --verify --deep --strict`).

If a future Citadel version offers these functions itself, go back to the downloaded package
(Xcode › project › Package Dependencies) and delete this folder.

## swift-nio-ssh

`Vendor/swift-nio-ssh` is a copy of the [Wellz26 fork of swift-nio-ssh](https://github.com/Wellz26/swift-nio-ssh)
**0.3.8** (tag `0.3.8`, commit `053c2aaa300c8c5bca0f3ed39b2eacfa6de07615`, Apache 2.0 license, see
`swift-nio-ssh/LICENSE.txt`), the SSH implementation used by Citadel. Citadel and Finder SSH use it as a
local package (`Vendor/Citadel/Package.swift` points to `../swift-nio-ssh`).

It is included to fix **key re-exchange** (rekeying): OpenSSH servers renegotiate the keys after some
amount of data or time. While that happened, the original refused to send channel messages with an error,
so an SFTP request was lost and the transfer (and then the whole connection) hung forever.

### Changes from the original

Every change is marked with `[Finder SSH]` in the source.

1. `Sources/NIOSSH/NIOSSHHandler.swift`: channel messages written during a key re-exchange are queued
   and sent, in order, as soon as it allows it (after our NEWKEYS); they are failed if the connection goes away.
2. `Sources/NIOSSH/Connection State Machine/SSHConnectionStateMachine.swift`: new
   `isRekeyingBeforeSendingNewKeys` property used by the handler.
3. `Package.swift`: library only (no examples, tests or documentation plugin); compiler warnings turned off.

### Updating swift-nio-ssh

1. Replace `Sources/NIOSSH` with the one of the new version (the version Citadel requires).
2. Redo changes 1 and 2, unless the new version handles key re-exchange itself.
3. Test a large transfer against an OpenSSH server started with `RekeyLimit 20M 30s` in its configuration.

---

# Vendor (italiano)

`Vendor/Citadel` è una copia di Citadel **0.12.1** (licenza MIT), usata come pacchetto Swift locale al posto
di quello scaricato, perché Finder SSH ha bisogno dei link simbolici via SFTP (per copiare correttamente
app e framework di macOS), che Citadel 0.12.1 non rende disponibili. Le modifiche, segnate nel codice con
`[Finder SSH]`, e le istruzioni per aggiornare Citadel sono descritte sopra.

`Vendor/swift-nio-ssh` è una copia di swift-nio-ssh **0.3.8** (fork Wellz26, licenza Apache 2.0), la libreria SSH
usata da Citadel. È inclusa per correggere la **rinegoziazione delle chiavi**: i server OpenSSH la avviano dopo una
certa quantità di dati o di tempo, e l'originale nel frattempo rifiutava di inviare i messaggi, perdendo una richiesta
SFTP e bloccando il trasferimento e poi l'intera connessione. Ora i messaggi vengono messi in coda e inviati appena
la rinegoziazione lo permette. Modifiche e istruzioni per aggiornarla sono descritte sopra.
