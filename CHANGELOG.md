# Changelog

🇬🇧 English · [🇮🇹 Italiano](CHANGELOG.it.md)

### 0.60.20 (2026-12-29) - Drop on the empty part of the list
- In list view, files can be dropped on the empty area below the rows and between rows: they go to the
  open folder (before, the drop was accepted only on a row or on the thin border of the window)

### 0.60.19 (2026-12-27) - Server services on the start screen
- The server cards on the start screen show name and address, then a row of icons, one per service:
  files (SFTP), Terminal, and Screen Sharing and SMB when the server offers them; each opens with one click
  and has a tooltip
- SMB file sharing (port 445) is recognised: it opens in the Finder from the card, the context menu and the Server menu

### 0.51.18 (2026-12-27) - Screen Sharing
- When a server has macOS Screen Sharing on (port 5900), a button next to it in the sidebar (saved connections
  and Network), on its icon in the start screen, in its context menu and in the Server menu opens the
  Screen Sharing app connected to it

### 0.50.17 (2026-12-26) - Macs over Thunderbolt, fix for macOS 14 Sonoma
- A Mac connected with a Thunderbolt cable (and Remote Login on) appears under Network as a separate
  "Thunderbolt" item: connecting from it sends files over the cable; it disappears when the cable is unplugged
- When the Mac loses the network a connection was using (cable unplugged, Wi-Fi turned off), the connection
  is closed within a few seconds with a message, instead of staying open with a file list that no longer responds
- On macOS 14 the app quit as soon as a connection opened, when it was about to show the files:
  the SFTP channel set-up used a run-time type check that the macOS 14 Swift runtime can't perform
- New "Buy Me a Coffee" item in the Help menu, to support development

### 0.47.14 (2026-12-25) - Terminal in one click
- A Terminal button next to each server in the sidebar and on the server icons of the start screen opens
  an SSH shell with one click, without the context menu; for the connected server it opens in the folder you're looking at

### 0.46.13 (2026-12-20) - macOS 14 Sonoma support
- Now runs on macOS 14 Sonoma or later (it required macOS 15 Sequoia)
- Fixed large transfers hanging and every following one failing: when the server renegotiated the
  encryption keys (OpenSSH does it after some amount of data or time) a request was lost and the connection hung.
  The SSH implementation (swift-nio-ssh) is now included in the project (`Vendor/swift-nio-ssh`) with the fix
- Faster transfers of folders with many files (apps, projects): up to 8 files are copied at the same time,
  and folders are explored and deleted in parallel too
- Downloaded folders always stay writable by you, even when they are read-only on the server:
  otherwise the Finder couldn't copy them and you couldn't delete them

### 0.45.12 (2026-12-20) - macOS apps and faithful copies
- Apps (`.app`) and other packages are recognized: kind ("Application"…) and no disclosure triangle
- Dragging to the Finder fixed: it used to receive a few-byte file (Finder SSH's internal reference)
  instead of the app, folder or file. The drag now carries only the item; moves inside Finder SSH
  are recognized when dropped on its own windows and still happen on the server, without downloading
- Downloads and uploads now copy folders faithfully: symbolic links stay links, permissions
  (e.g. the executable bit) and modification dates are kept; copied apps keep a valid code signature
- Uploading a package that already exists replaces it entirely instead of merging it
- Safer downloads: nothing is ever written through a symbolic link, and invalid names sent by the server are ignored
- The Citadel SSH library is now included in the project (`Vendor/Citadel`) with a small addition
  for symbolic links over SFTP and a fix for reading them

### 0.44.11 (2026-12-20) - No more silent failures when saving app data
- If the saved password can't be passed to Terminal, Finder SSH now says why (alert with "Show Log" and
  a Connection Log entry) instead of silently letting `ssh` ask for it
- Problems with the data folder `~/Library/Application Support/FinderSSH` are explained precisely,
  including a symbolic link pointing to a folder that doesn't exist
- Server keys that can't be saved are reported in the Connection Log
- In Terminal, when the saved password can't be used (code already used or expired, password no longer
  in the Keychain), a message explains why before `ssh` asks for it

### 0.44.10 (2026-12-20) - User guide
- New user guide, in English and Italian, published at <https://zufolo441.github.io/FinderSSH/>
  (Hugo + Hextra site in `docs/`, published to GitHub Pages by a GitHub Action)
- Help › Finder SSH Help (⌘?) and a link in the About window open the guide in the interface language
- The README now describes the project; usage instructions moved to the guide

### 0.43.9 (2026-12-20) - Connection log and clearer login errors
- New "Connection Log" window (Server menu, ⌥⌘L, and "Show Log" button in connection errors): connection steps,
  server key, authentication method, errors and SSH library messages, with search, copy, save and clear;
  passwords and passphrases are never logged
- When login is refused, Finder SSH asks the server (with the system `ssh`, sending no credentials) which methods
  it accepts: if it doesn't accept passwords (as FreeBSD by default) the message says so and explains how to enable
  them on the server, instead of reporting a wrong password and asking for it again
- Clearer messages for SSH keys that the server rejects or doesn't accept

### 0.42.8 (2026-12-19) - Terminal without opening the browser
- "Open in Terminal" in the context menu of saved connections, in the sidebar and on the connection icons
  shown when not connected: opens an SSH shell directly, with the saved credentials, without connecting the browser;
  the shell starts in the connection's initial folder, if set, otherwise in the home folder
- "Edit…" in those menus opens the connections manager on that connection

### 0.41.7 (2026-12-19) - Terminal with saved credentials
- The Terminal opens without asking for the password: the password or passphrase saved in the Keychain
  is handed to `ssh` by Finder SSH itself (SSH_ASKPASS), with a one-time code that expires after two minutes;
  the password is never written to disk
- The server key already verified by Finder SSH is passed to `ssh`, which no longer asks to confirm it
- If the secret isn't saved (or the connection is a one-off), `ssh` asks its questions in the Terminal as before

### 0.40.6 (2026-12-19) - Network servers and Terminal
- New "Network" section in the sidebar with the SSH servers found on the local network: Bonjour (`_ssh._tcp`,
  `_sftp-ssh._tcp`) and a scan of port 22 in the Mac's subnets, with DNS name and server software
- Search in other subnets too (address/mask or range, up to 4096 addresses), remembered between launches
- Clicking a server found on the network: one-off connection (not saved, password not stored) or creation
  of a saved connection; "Save as Connection…" saves the current one
- "Terminal" toolbar button: opens an SSH shell in Terminal, already in the current folder;
  "Open in Terminal" in the context menus too
- macOS asks for the "Local Network" permission at the first search

### 0.30.5 (2026-12-18) - Drag and drop to and from the Finder
- Folders (not only files) can be dragged to the Finder: they are downloaded in full when dropped,
  with progress and cancellation in the transfers
- Files and folders can be dropped from the Finder onto a folder in the window (also one expanded with the
  disclosure triangle, or a folder icon) to upload them right there, with a warning if something would be replaced
- Dragging items from one folder to another within the window moves them on the server, without downloading them
- Temporary drag files are deleted after one day

### 0.20.4 (2026-12-18) - Outline view
- In list view folders have a disclosure triangle, as in the Finder: the contents open below the folder
  without entering it, on several levels too; the contents are read from the server only when the folder is opened
- ⌥-click on the triangle also expands subfolders (up to three levels); → and ← expand and collapse the selected folder
- Sorting, hidden files, opening, download, rename, delete and Quick Look also work on items inside expanded
  folders; Refresh and changes keep the folders expanded
- During search and in icon view the list stays flat

### 0.10.3 (2026-12-14)
- About window

### 0.10.2 (2026-12-14)
- New app icon (Finder style with an SSH prompt)
- Homebrew cask: updated depends_on syntax

### 0.10.1 (2026-12-14)
- English interface besides Italian (String Catalog), English README
- App identifier: eu.zacware.FinderSSH
- Publishing script for GitHub and Homebrew (scripts/pubblica.sh)
- The distribution script finds Xcode even when xcode-select points to the Command Line Tools
- MIT license

### 0.10.0 (2026-12-14) - Initial release
