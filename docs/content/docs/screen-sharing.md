---
title: Screen Sharing
weight: 7
---

Since version 0.51.18, if a server has macOS **Screen Sharing** turned on (or another VNC server on port 5900),
Finder SSH lets you see and control its screen with one click, using the Mac's **Screen Sharing** app.

## Where to find it

When Screen Sharing answers, the {{< icon "desktop-computer" >}} button appears:

- next to the server in the sidebar, both among saved connections and under **Network**;
- on the server's icon on the start screen, next to the Terminal button;
- in the server's context menu (right-click): **Open in Screen Sharing**;
- in the **Server › Open in Screen Sharing** menu, for the server you're connected to.

The button opens Screen Sharing already connected to the server, with your user name: enter the password of the
remote Mac's account there (Screen Sharing can remember it in the Keychain).

## How Finder SSH knows

For each server shown, it tries to connect to port **5900** and checks that a screen sharing server answers.
The check is repeated at most every two minutes. If you've just turned on Screen Sharing on the server, the button
appears at the next check.

To turn it on on a Mac: System Settings › General › Sharing › **Screen Sharing**.
