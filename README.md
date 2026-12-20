# Finder SSH

🇬🇧 English · [🇮🇹 Italiano](README.it.md)

A native macOS app (SwiftUI) for browsing remote file systems over SSH/SFTP, with the look and feel of the Finder.

## Getting started

1. Open `FinderSSH.xcodeproj` in Xcode (the Swift Package dependencies are downloaded on first launch).
2. Press ▶︎ (Product › Run, ⌘R).

## Features

- Sidebar with saved servers, Home, Root and per-server Favorites.
- List view (sortable columns: name, date, size, kind, permissions, owner) and icon view.
- **Network** section in the sidebar: lists the SSH servers on the local network (those announcing themselves
  via Bonjour and those answering on port 22 in the Mac's subnets), so you don't have to remember addresses.
  From the ⋯ menu you can also search other subnets (e.g. `10.0.5.0/24` or `10.0.5.10-50`, up to 4096 addresses),
  which are remembered. Clicking a server asks for credentials for a one-off connection, or creates a saved
  connection; a one-off connection can be saved later.
- **Terminal** toolbar button: opens an SSH shell on the server, already in the current folder
  (from the context menu also in a selected folder), using the connection's saved credentials:
  no password to type and no host key confirmation. "Open in Terminal" in the context menu of a saved
  connection (sidebar or connection icons) opens the shell directly, without connecting the browser.
- **Connection Log** window (Server menu, ⌥⌘L): connection steps, server key, authentication and errors;
  if the server doesn't accept the login method used, the error says which methods it accepts.
- Finder-style outline: the disclosure triangle next to a folder shows its contents without entering it
  (→ / ← on the keyboard, ⌥-click also expands subfolders, up to three levels).
- Toolbar: Back/Forward, view mode, Actions, Upload, Download, Transfers, **Connections**, Info, search.
  - Click **Connections** to open the connection manager. The arrow menu lists your servers for a quick connect.
- Downloads (folders included) to ~/Downloads or a folder of your choice; uploads by dragging from the Finder.
- Drag and drop files and folders to and from the Finder: drag them to the Finder to download,
  drop them on a folder in the window to upload there. Within the window, dragging moves items
  on the server, as in the Finder.
- New folder, rename, delete (recursive too), copy path.
- Double-click a file to open it with its default app. Space: Quick Look.
- Info panel (⌘I) with permissions, owner and dates.
- Password or key authentication (Ed25519, ECDSA, RSA with `rsa-sha2-512`, passphrase-protected keys too).
  Passwords and passphrases are stored in the Keychain.
- Server key verification on first connection, with a warning if it changes
  (stored in `~/Library/Application Support/FinderSSH/known_hosts.json`).
- Host import from `~/.ssh/config`.
- "Open SSH Shell in Terminal" (Server menu).
- Italian and English user interface: the language follows the system settings.

## Keyboard shortcuts

| Action | Keys |
|---|---|
| Connections | ⌘K |
| New folder | ⇧⌘N |
| Open / Enclosing folder | ⌘↓ / ⌘↑ |
| Back / Forward | ⌘[ / ⌘] |
| Go to folder | ⇧⌘G |
| Delete | ⌘⌫ |
| Icons / List | ⌘1 / ⌘2 |
| Hidden files | ⇧⌘. |
| Refresh | ⌘R |

## Distribution

```
./scripts/crea-distribuzione.sh
```

Creates `dist/FinderSSH-<version>.dmg` and `dist/FinderSSH-<version>.pkg` (Universal app, Apple Silicon and Intel).
For Developer ID signing and notarization, see the instructions at the top of the script.

## Translations

The strings live in the String Catalog `FinderSSH/Localizable.xcstrings` (source language: Italian).
New strings show up in the catalog after a build in Xcode, where they can be translated.
To add a language: in Xcode, project › Info › Localizations › **+**.

## Project layout

- `FinderSSH/App` – app entry point, menus, `BrowserModel` (window state).
- `FinderSSH/Models` – saved connections, Keychain, remote items, transfers.
- `FinderSSH/SSH` – SFTP session (Citadel), OpenSSH key parsing, host key verification.
- `FinderSSH/Views` – SwiftUI interface.
- `FinderSSH/CBcrypt` – bcrypt_pbkdf (OpenBSD) for decrypting passphrase-protected keys.

## Known limitations

- `~/.ssh/known_hosts` and `ssh-agent` are not used: keys must be selected as files.
- "keyboard-interactive" authentication (e.g. OTP/2FA) is not supported, only passwords and keys.
- Files opened with a double-click are temporary copies: changes are not uploaded back to the server.

## License

MIT – see [LICENSE](LICENSE).
