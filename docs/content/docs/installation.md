---
title: Installation
weight: 1
---

Finder SSH requires **macOS 14 Sonoma** or later, on Apple Silicon or Intel Macs.

## With Homebrew

```sh
brew install --cask zufolo441/tap/finder-ssh
```

To update it later:

```sh
brew upgrade --cask finder-ssh
```

## By hand

1. Open the [Releases](https://github.com/zufolo441/FinderSSH/releases) page and download the latest
   `FinderSSH-<version>.dmg` (or the `.pkg` installer).
2. Open the DMG and drag **Finder SSH** to the **Applications** folder,
   or open the PKG and follow the installer.
3. Open Finder SSH from Launchpad or from the Applications folder.

{{< callout type="warning" >}}
Finder SSH is not signed with a Developer ID. If macOS blocks it on first launch, open
**System Settings › Privacy & Security** and click **Open Anyway**. You only need to do this the first time.
{{< /callout >}}

## Permissions macOS may ask for

- **Local network**: needed to list the [servers on your network](../network). If you refuse,
  everything else keeps working; you can change your mind in
  System Settings › Privacy & Security › Local Network.
- **Keychain**: when you save a password or passphrase, macOS may ask to let Finder SSH use the Keychain.

## Uninstall

Drag Finder SSH to the Trash (or run `brew uninstall --cask finder-ssh`).
Saved connections and server keys stay in `~/Library/Application Support/FinderSSH`;
passwords stay in the Keychain under the "FinderSSH" entries. Delete them if you don't need them any more.
