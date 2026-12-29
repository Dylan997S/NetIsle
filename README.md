# Isle · 网屿

[简体中文](docs/zh-Hans.md) · [Download the interactive demo](https://github.com/Dylan997S/isle/releases/latest/download/Isle-Showcase.html) · [Watch the 32-second tour](https://github.com/Dylan997S/isle/releases/latest/download/Isle-2.1-EN.mp4) · [Releases](https://github.com/Dylan997S/isle/releases)

[![Isle on iPhone and the web, showing the same example homelab in two local libraries](docs/media/isle-en.jpg)](https://github.com/Dylan997S/isle/releases/latest/download/Isle-2.1-EN.mp4)

**Your NAS at home and the one at the cabin both use the same LAN address. Which one opens when you tap a shortcut?**

Isle shows the **site, route and service** together. Choose your current site to use its local network. Other sites keep their own Tailscale destinations. If a route is missing or ambiguous, Isle puts that connection on hold.

## Try the example

Download [Isle-Showcase.html](https://github.com/Dylan997S/isle/releases/latest/download/Isle-Showcase.html) and open the saved file in a desktop browser. It runs offline with eight fictional devices. It cannot import your library or open a real service.

1. Open **Tailscale → Local & remote addresses**. Harbor NAS and Cabin NAS share `192.0.2.4`. Compare their separate Tailscale addresses.
2. Select **Cabin**. The cabin switches to LAN. Harbor stays on Tailscale. Return to **Away** to see the earlier results for that route.
3. Select the warning for **Cabin NAS**. SSH timed out. DSM and SMB still respond. **Open DSM** previews the destination in demo mode.

[![A short, silent tour of route selection, service status and the network map on iPhone and web](docs/media/tour.gif)](https://github.com/Dylan997S/isle/releases/latest/download/Isle-2.1-EN.mp4)

## Use your own devices

| | What you need | Start here |
| --- | --- | --- |
| **iPhone** | iOS 17+, macOS and Xcode | Open [Isle.xcodeproj](Isle.xcodeproj), select the Isle scheme and an iPhone simulator. For your phone, select your own signing team and bundle ID locally. |
| **Web** | Node.js 22+ | From the project root run `node Web/server.cjs` and open [the local console](http://127.0.0.1:47852/). No npm install. |
| **Tailscale** | An existing connection on the device running Isle | Add a unique node IP or full MagicDNS name. You can give a service a different port for remote access. |

The web server listens on IPv4 loopback. **Keep it there.** Run a local copy on each computer you trust. The iPhone app and web console each keep their own library. Transfer settings by reviewing a JSON export on the other device. Exports contain plain-text addresses and paths.

## What a check tells you

- **Reachable** means a TCP connection opened at that moment. Sign-in, storage health and application responses are separate questions. Results age after three minutes.
- Pin a service, search across sites, or hand a destination to a browser or a compatible SSH, SMB, RDP or VNC client. External applications handle credentials.
- Compare the history of each path. Optional task summaries come from a read-only HTTPS endpoint that you configure and fetch manually.
- Switch between English and Simplified Chinese. Personal labels stay as entered. Two brief cues mark route changes and saves. Mute them under **Settings → Interface sounds**.

Automatic checks start off. Isle uses the network routes your system already has. It does not manage your tailnet, request an admin key or operate a hosted relay.

## Inside the project

[User guide](docs/en.md) · [Web console and task format](Web/README.md) · [Build and test](CONTRIBUTING.md) · [Security and data handling](SECURITY.md) · [MIT license](LICENSE)

The [SwiftUI client](App) and [local web console](Web) share an export format. Their [device models](Tools/Miniatures.py) and [coastal scenes](Tools/Seascape.html) are built from primitives. The two short sounds are bundled for offline use.

Inspired by [Ash Hart’s Orbit demo](https://x.com/ashxhart/status/2137112994353905997). Isle is an independent project with its own implementation, artwork and audio. It is unaffiliated with Orbit and Tailscale.
