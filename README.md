# NetIsle · 网屿

[简体中文](docs/zh-Hans.md) · [Download the interactive demo](https://github.com/Dylan997S/NetIsle/releases/latest/download/NetIsle-Showcase.html) · [Watch the 32-second tour](https://github.com/Dylan997S/NetIsle/releases/latest/download/NetIsle-2.2-EN.mp4) · [Releases](https://github.com/Dylan997S/NetIsle/releases)

[![NetIsle on iPhone and the web, showing the same example homelab in two local libraries](docs/media/netisle-en.jpg)](https://github.com/Dylan997S/NetIsle/releases/latest/download/NetIsle-2.2-EN.mp4)

**Three sites. Eight devices. One dashboard.**

Open Remote Desktop on a studio PC, check Proxmox at home, or find a cabin router without digging through bookmarks. NetIsle groups computers, servers, routers, NAS and other devices by site. Save each service once and see its address, route and last check together on iPhone or the web.

Choose your current site to use its LAN. Other sites keep their Tailscale destinations. If a route is missing or ambiguous, NetIsle puts that connection on hold.

## Try the example

Download [NetIsle-Showcase.html](https://github.com/Dylan997S/NetIsle/releases/latest/download/NetIsle-Showcase.html) and open the saved file in a desktop browser. It runs offline with eight fictional devices. It cannot import your library or open a real service.

1. Open **Network map**. Explore Harbor, Studio and Cabin. Eight devices expose 18 services.
2. Find **Pixel Tower** in Studio for Remote Desktop. In Harbor, inspect **Atlas PVE** for Proxmox, **Harbor Router** for the admin page and **Harbor NAS** for file sharing.
3. Select **Cabin** as your location. **Tide Mini** switches to LAN while **Pixel Tower** stays on Tailscale. Compare both routes in **Local & remote addresses**.
4. Return to **Away**. On **Cabin NAS**, SSH timed out while DSM and SMB still respond. Check each service separately.

[![A short, silent tour of route selection, service status and the network map on iPhone and web](docs/media/tour.gif)](https://github.com/Dylan997S/NetIsle/releases/latest/download/NetIsle-2.2-EN.mp4)

## Use your own devices

| | What you need | Start here |
| --- | --- | --- |
| **iPhone** | iOS 17+, macOS and Xcode | Open [NetIsle.xcodeproj](NetIsle.xcodeproj), select the NetIsle scheme and an iPhone simulator. For your phone, select your own signing team and bundle ID locally. |
| **Web** | Node.js 22+ | From the project root run `node Web/server.cjs` and open [the local console](http://127.0.0.1:47852/). No npm install. |
| **Tailscale** | An existing connection on the device running NetIsle | Add a unique node IP or full MagicDNS name. You can give a service a different port for remote access. |

The web server listens on IPv4 loopback. **Keep it there.** Run a local copy on each computer you trust. The iPhone app and web console each keep their own library. Transfer settings by reviewing a JSON export on the other device. Exports contain plain-text addresses and paths.

## What a check tells you

- **Reachable** means a TCP connection opened at that moment. Sign-in, storage health and application responses are separate questions. Results age after three minutes.
- Pin a service, search across sites, or hand a destination to a browser or a compatible SSH, SMB, RDP or VNC client. External applications handle credentials.
- Compare the history of each path. Optional task summaries come from a read-only HTTPS endpoint that you configure and fetch manually.
- Switch between English and Simplified Chinese. Personal labels stay as entered. Two brief cues mark route changes and saves. Mute them under **Settings → Interface sounds**.

Automatic checks start off. NetIsle uses the network routes your system already has. It does not manage your tailnet, request an admin key or operate a hosted relay.

## Upgrading to NetIsle 2.2

The project and Xcode scheme now use NetIsle. Existing storage paths and preference keys stay in place. Keep your previous bundle ID and signing team when updating an existing iPhone build.

## Inside the project

[User guide](docs/en.md) · [Web console and task format](Web/README.md) · [Build and test](CONTRIBUTING.md) · [Security and data handling](SECURITY.md) · [MIT license](LICENSE)

The [SwiftUI client](App) and [local web console](Web) share an export format. Their [device models](Tools/Miniatures.py) and [coastal scenes](Tools/Seascape.html) are built from primitives. The two short sounds are bundled for offline use.

Inspired by [Ash Hart’s Orbit demo](https://x.com/ashxhart/status/2137112994353905997). NetIsle is an independent project with its own implementation, artwork and audio. It is unaffiliated with Orbit and Tailscale.
