---
title: Connection log and login problems
linkTitle: Connection log
weight: 7
---

## The Connection Log window

Choose **Server › Connection Log** (⌥⌘L), or click **Show Log** in a connection error.
The log shows, for every connection:

- the server, port and user;
- the login method (and the key file, for keys);
- the server key, and whether it was already known, new or changed;
- whether the login succeeded, the opening of the file channel, disconnections and errors.

Click **Details** to also see the technical messages of the SSH library. You can **search** the log,
**copy** the messages shown, **save** them to a text file and **clear** the log.

{{< callout type="info" >}}
Passwords and passphrases are **never** written to the log, so you can safely send it to whoever helps you.
{{< /callout >}}

## "Login method not accepted by the server"

SSH servers can accept different login methods: password, keys, and others.
When a login is refused, Finder SSH asks the server which methods it accepts (without sending any credentials)
and tells you what's wrong:

- **The server doesn't accept passwords.** The password wasn't even checked, so typing it again won't help.
  Some systems, such as **FreeBSD**, don't accept the `password` method out of the box.
  To enable it, on the server set

  ```text
  PasswordAuthentication yes
  ```

  in `/etc/ssh/sshd_config` and restart the SSH service (on FreeBSD: `service sshd restart`;
  on most Linux systems: `sudo systemctl restart ssh` or `sshd`). Alternatively, use an SSH key.

- **The server doesn't accept SSH keys.** Use a password, or enable `PubkeyAuthentication yes` on the server.

- **The server accepts passwords but refused yours.** Check user and password; Finder SSH asks for the password again.

- **The server refused the key.** The key is probably not among the authorized keys of that user.
  Add the **public** key (the `.pub` file) to `~/.ssh/authorized_keys` on the server, for example with
  `ssh-copy-id -i ~/.ssh/id_ed25519.pub user@server` from the Terminal.

## Other common errors

| Message | What to check |
|---|---|
| The connection timed out / can't be reached | Address and port; that the server is on; firewall or VPN |
| The server key has changed | See [The server key](../connections#the-server-key) |
| SFTP not available | The server must offer the SFTP subsystem (`Subsystem sftp …` in `sshd_config`) |
| Wrong passphrase | The passphrase of the key file, not the server password |
