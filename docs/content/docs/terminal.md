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

Right-click a saved connection — in the sidebar or among the icons shown when you're not connected —
and choose **Open in Terminal**. The shell starts in the connection's initial folder, or in the home folder.

## Credentials and server key

- If the password or passphrase is **saved in the Keychain**, you don't need to type it:
  Finder SSH hands it to `ssh` itself, through a one-time code that expires after two minutes.
  The password is never written to disk.
- The server key already verified by Finder SSH is passed to `ssh`, so the Terminal doesn't ask you to confirm it again.
- For one-off connections, or when nothing is saved, `ssh` asks its questions in the Terminal as usual.
