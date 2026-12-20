# Finder SSH

🇬🇧 English · [🇮🇹 Italiano](README.it.md)

A native macOS app (SwiftUI) for browsing remote file systems over SSH/SFTP, with the look and feel of the Finder.

**📖 User guide: <https://zufolo441.github.io/FinderSSH/>** (also in the app: Help › Finder SSH Help, ⌘?)

## Highlights

- Finder-style window: sidebar, list with disclosure triangles and icon view, Quick Look, Get Info.
- Drag and drop to and from the Finder; moves on the server by dragging inside the window.
- SSH servers on the local network listed automatically (Bonjour and port 22 scan), other subnets on request.
- One-click SSH shell in Terminal, in the current folder, with the saved credentials.
- Password or key authentication (Ed25519, ECDSA, RSA, passphrase-protected keys too); secrets in the Keychain.
- Server key verification, connection log, import from `~/.ssh/config`.
- Italian and English interface.

## Installation

Requires macOS 14 Sonoma or later.

```sh
brew install --cask zufolo441/tap/finder-ssh
```

or download the DMG/PKG from the [Releases](https://github.com/zufolo441/FinderSSH/releases) page.

## Building from source

1. Open `FinderSSH.xcodeproj` in Xcode (the Swift Package dependencies are downloaded on first launch).
2. Press ▶︎ (Product › Run, ⌘R).

## Distribution

```
./scripts/crea-distribuzione.sh
```

Creates `dist/FinderSSH-<version>.dmg` and `dist/FinderSSH-<version>.pkg` (Universal app, Apple Silicon and Intel).
For Developer ID signing and notarization, see the instructions at the top of the script.

## User guide

The guide lives in `docs/` (a [Hugo](https://gohugo.io) site with the [Hextra](https://imfing.github.io/hextra/) theme,
in English and Italian) and is published to GitHub Pages by `.github/workflows/docs.yaml` whenever `docs/` changes.

- Preview: `cd docs && hugo server`, then open <http://localhost:1313/FinderSSH/> (requires Hugo and Go).
- Pages: `docs/content/docs/<page>.md` (English) and `<page>.it.md` (Italian).
- To enable publishing on a fork: Settings › Pages › Source: **GitHub Actions**.

## Translations

The strings live in the String Catalog `FinderSSH/Localizable.xcstrings` (source language: Italian).
New strings show up in the catalog after a build in Xcode, where they can be translated.
To add a language: in Xcode, project › Info › Localizations › **+**.

## Project layout

- `FinderSSH/App` – app entry point, menus, `BrowserModel` (window state).
- `FinderSSH/Models` – saved connections, Keychain, remote items, transfers, connection log.
- `FinderSSH/Network` – discovery of SSH servers on the local network.
- `FinderSSH/SSH` – SFTP session (Citadel), OpenSSH key parsing, host key verification, Terminal askpass helper.
- `FinderSSH/Views` – SwiftUI interface.
- `FinderSSH/CBcrypt` – bcrypt_pbkdf (OpenBSD) for decrypting passphrase-protected keys.
- `docs` – user guide (Hugo + Hextra).
- `Vendor/Citadel` – the Citadel SSH library with a small addition for symbolic links (see `Vendor/README.md`).
- `Vendor/swift-nio-ssh` – the SSH implementation used by Citadel, with a fix for key re-exchange.

## Known limitations

- `~/.ssh/known_hosts` and `ssh-agent` are not used: keys must be selected as files.
- Only password and key authentication: one-time codes (OTP/2FA) are not supported.
- Files opened with a double-click are temporary copies: changes are not uploaded back to the server.
- SFTP doesn't carry macOS extended attributes (tags, Finder comments, resource forks): they are not copied.

## License

MIT – see [LICENSE](LICENSE).
