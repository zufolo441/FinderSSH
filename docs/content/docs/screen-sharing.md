---
title: Screen Sharing and SMB
weight: 7
---

Besides SSH, a server can offer other services. Finder SSH recognises:

- macOS **Screen Sharing**, or another VNC server on port 5900 (since version 0.51.18): it opens in the Mac's
  **Screen Sharing** app, to see and control the server's screen;
- **SMB file sharing** on port 445 (since version 0.60.19), used by Macs with File Sharing on, by Windows and by
  many NAS devices: it opens in the **Finder**.

## Cards on the start screen

Since version 0.60.19, when you're not connected, each saved connection is a card with its name, its address and
a row of icons, one for each service the server offers:

| Icon | Service | What it does |
|---|---|---|
| {{< icon "server" >}} | Files (SFTP) | opens the server in Finder SSH |
| {{< icon "terminal" >}} | Terminal | opens an SSH shell ([Terminal](../terminal)) |
| {{< icon "desktop-computer" >}} | Screen Sharing | opens Screen Sharing connected to the server |
| {{< icon "folder" >}} | SMB | opens the file share in the Finder |

Files and Terminal are always there; Screen Sharing and SMB appear only if the server answers.
Hovering over an icon tells you what it does.

## Other places to open them

- **Sidebar**: the {{< icon "desktop-computer" >}} Screen Sharing button appears next to the server, both among
  saved connections and under **Network**.
- The server's **context menu** (right-click): **Open in Screen Sharing** and **Open SMB Share in Finder**.
- The **Server** menu, for the server you're connected to: the same two items.

Screen Sharing and the Finder open with your user name already filled in: enter the password of your account on the
server there (both can remember it in the Keychain).

## How Finder SSH knows

For each server shown, it tries to connect to port **5900**, checking that a screen sharing server answers, and to
port **445**. The check is repeated at most every two minutes: if you've just turned on a service on the server,
the icon appears at the next check.

To turn them on on a Mac: System Settings › General › Sharing › **Screen Sharing** and **File Sharing**.
