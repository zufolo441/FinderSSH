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

## Macs connected with a Thunderbolt cable

Since version 0.50.17, when you connect two Macs with a Thunderbolt (or USB4) cable and the other Mac has
**Remote Login** turned on, that Mac appears under **Network** with the {{< icon "lightning-bolt" >}} icon and the label
**Thunderbolt**, even if it's already listed through Wi-Fi or the wired network. Connecting from that item sends
files over the cable, usually much faster. The item disappears when you unplug the cable; if you were connected, after a few seconds
Finder SSH closes the connection and tells you (the same happens with any network, for example when you turn off Wi-Fi).

To save it, choose **Create Connection…** in the connection window: the suggested name ends with "(Thunderbolt)".
The address (169.254.x.x) is assigned by the Macs themselves and usually stays the same, but it can change: if the
saved connection stops answering, connect again from the item under **Network**.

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
