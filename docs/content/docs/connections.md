---
title: Connections
weight: 2
---

A **connection** remembers how to reach a server: address, port, user, login method and starting folder.
Saved connections appear under **Servers** in the sidebar and, when you're not connected,
as icons in the middle of the window.

## Create a connection

{{% steps %}}

### Open the connection manager

Click **Connections** in the toolbar, choose **Server › Connections…** (⌘K)
or **Server › New Connection…** (⇧⌘K).

### Fill in the server details

- **Name**: how the connection is shown in the sidebar (optional: the address is used otherwise).
- **Address**: host name or IP address, e.g. `example.com` or `192.168.1.10`.
- **Port**: usually `22`.
- **User**: the account name on the server.

### Choose how to log in

- **Password**: type it to save it in the macOS Keychain, or leave it empty to be asked at every connection.
- **Private key**: click **Choose…** and select the key file (usually in `~/.ssh`, e.g. `id_ed25519`).
  If the key is protected by a passphrase, type it to save it in the Keychain, or leave it empty to be asked.

Ed25519, ECDSA and RSA keys in OpenSSH format are supported.

### Connect

Optionally set an **Initial folder** (otherwise you start in the user's home folder), then click **Connect**.

{{% /steps %}}

## Import from `~/.ssh/config`

If you already use `ssh` in the Terminal, click **Import from ~/.ssh/config** in the connection manager:
every `Host` in your SSH configuration becomes a connection, with its address, port, user and key.

## The server key

Every SSH server has its own key, which proves that you are talking to the right computer.

- **First connection**: Finder SSH shows the key's fingerprint and asks you to confirm it.
  If you want to be sure, compare it with the one shown by the server administrator
  (on the server: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`).
- **Next connections**: the key is checked silently.
- **If the key changes**, Finder SSH warns you before connecting. This happens when the server has been
  reinstalled or its keys regenerated, but it can also mean that someone is intercepting the connection:
  accept the new key only if you know why it changed.

To forget a key (for example after reinstalling a server on purpose), select the connection in the manager
and click **Forget Server Key** in the **Security** section.

## Edit, connect, disconnect

- **Connect**: click a connection in the sidebar; or, on the start screen, the {{< icon "server" >}} icon on its card
  (since version 0.60.19 each card shows one icon per service the server offers, see
  [Screen Sharing and SMB](../screen-sharing)); or use the arrow menu next to **Connections** in the toolbar
  for a quick list.
- **Edit**: right-click a connection and choose **Edit…**.
- **Disconnect**: **Server › Disconnect** (⌘E).

If the password is wrong, Finder SSH asks for it again. If the server doesn't accept the login method at all,
see [Connection log and login problems](../connection-log).
