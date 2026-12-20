---
title: Servers on the network
linkTitle: Network
weight: 5
---

The **Network** section of the sidebar lists the SSH servers on your local network, so you don't need
to remember their addresses. Finder SSH finds them in two ways:

- servers that announce themselves with **Bonjour** (for example Macs with Remote Login turned on);
- a quick check of **port 22** on the addresses of the networks your Mac is connected to.

For each server you see its name (when available) and the SSH software it runs.

{{< callout type="warning" >}}
On company or university networks, scanning addresses may be noticed by security systems.
If in doubt, ask your network administrator before using the search in other subnets.
{{< /callout >}}

## Connecting to a found server

Click a server: Finder SSH asks for the user and the password or key.

- **Connect** opens a **one-off connection**, which is not saved. While connected you can still save it:
  right-click its row in the sidebar and choose **Save as Connection…**.
- **Create Connection…** adds it to your saved connections, with name and options.

## Searching other subnets

To find servers on networks your Mac isn't directly connected to (for example a server room reached through a VPN),
click the **⋯** button next to **Network**, choose **Search Another Subnet…** and enter:

- an address with mask, e.g. `10.0.5.0/24`;
- or a range, e.g. `10.0.5.10-50`.

Up to 4096 addresses per subnet. The subnets you add are remembered and searched every time.

## If no server appears

- macOS must allow Finder SSH to use the **local network**: System Settings › Privacy & Security › Local Network.
- The server must accept connections on port 22. Servers on other ports are not found by the search:
  add them as a [connection](../connections).
- Click **⋯ › Search Again** to repeat the search.
