---
title: Questions and answers
linkTitle: FAQ
weight: 10
---

{{% details title="Do I need to install anything on the server?" closed="true" %}}
No. Finder SSH uses SFTP, which comes with the SSH server on Linux, macOS, FreeBSD and most other systems.
{{% /details %}}

{{% details title="Where are my passwords stored?" closed="true" %}}
In the macOS Keychain, never in plain files. Saved connections (without passwords) are in
`~/Library/Application Support/FinderSSH`.
{{% /details %}}

{{% details title="Does Finder SSH use ~/.ssh/known_hosts or ssh-agent?" closed="true" %}}
No. Server keys are kept in Finder SSH's own list (`known_hosts.json` in `~/Library/Application Support/FinderSSH`),
and keys are selected as files. You can import your hosts from `~/.ssh/config`.
{{% /details %}}

{{% details title="I edited a file opened with a double-click, but the server still has the old version." closed="true" %}}
Files opened with a double-click are temporary copies on your Mac: changes are not uploaded automatically.
Save the file somewhere and drag it back into the window to upload it.
{{% /details %}}

{{% details title="The password is right but Finder SSH says the server doesn't accept it." closed="true" %}}
The server doesn't accept the `password` login method: see
[Login method not accepted by the server](../connection-log#login-method-not-accepted-by-the-server).
{{% /details %}}

{{% details title="Does it support two-factor authentication (one-time codes)?" closed="true" %}}
Not at the moment: only passwords and SSH keys.
{{% /details %}}

{{% details title="Can I delete files to a Trash?" closed="true" %}}
No: servers have no Trash, so deleting is permanent. Finder SSH asks for confirmation first.
{{% /details %}}

## Found a bug or have an idea?

Open an issue on [GitHub](https://github.com/zufolo441/FinderSSH/issues). If it's about connecting,
attach the [connection log](../connection-log): it never contains passwords.
