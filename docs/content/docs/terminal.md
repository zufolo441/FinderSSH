---
title: Terminal
weight: 6
---

Sometimes a shell is quicker than a file browser. Finder SSH opens one for you in the **Terminal** app,
already logged in.

## From the current folder

While connected, click **Terminal** in the toolbar, or choose **Server › Open SSH Shell in Terminal** (⌥⌘T):
the shell starts **in the folder you're looking at**. Right-click a folder and choose **Open in Terminal**
to start in that folder instead.

## Without connecting the browser

Click the {{< icon "terminal" >}} button (since version 0.47.14) next to a saved connection, in the sidebar
or on its card on the start screen when you're not connected (or right-click it and choose **Open in Terminal**).
The shell starts in the connection's initial folder, or in the home folder.
For the server you're connected to, the sidebar button opens the shell in the folder you're looking at.

## Credentials and server key

- If the password or passphrase is **saved in the Keychain**, you don't need to type it:
  Finder SSH hands it to `ssh` itself, through a one-time code that expires after two minutes.
  The password is never written to disk.
- The server key already verified by Finder SSH is passed to `ssh`, so the Terminal doesn't ask you to confirm it again.
- For one-off connections, or when nothing is saved, `ssh` asks its questions in the Terminal as usual.

## If the Terminal asks for the password anyway

If Finder SSH can't pass the saved password, it tells you why in an alert and in the
[Connection Log](../connection-log). The most common cause is that its data folder,
`~/Library/Application Support/FinderSSH`, can't be written (for example a symbolic link to a folder that
doesn't exist): fix the folder and open the Terminal again.

In the Terminal, a line starting with "Finder SSH:" explains why the password must be typed by hand
(for example after a wrong password, because the one-time code has already been used).
