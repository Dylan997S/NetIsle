# NetIsle 2.2.0

[NetIsle](../README.md) · [简体中文](zh-Hans.md) · [Web console guide](../Web/README.md)

NetIsle groups your PCs, Macs, servers, routers and storage by site. A native iPhone app and a local web console share the same JSON format. Each client uses its own network connection.

## See it in action

1. On the welcome screen, choose **Explore the demo** on iPhone or **Explore demo** on the web. The sample library is separate from your own. It never contacts the example addresses.
2. In **Network map**, open the studio PC, the Harbor server and the cabin gateway. Compare their Remote Desktop, Proxmox and router shortcuts. Check the Mac and the NAS for screen sharing and file sharing.
3. Choose **Tailscale → Local & remote addresses**. Harbor and Cabin deliberately reuse a LAN address. Their Tailscale destinations are different.
4. Choose **Cabin** as your current network. Only devices at that site switch to LAN. Return to **Away** to see the saved Tailscale checks again.
5. Open **Network map**, **Activity** and **Tasks**. Try the Mist, Dusk or Aurora theme in Settings.

## Interface sounds

By default, choosing a different route plays a quiet tick. Saving a device or a pinned service plays a short confirmation. Switch them off under **Settings → Interface sounds**. Each client remembers this setting. Refreshes and connection failures stay silent. The iPhone app uses the ambient audio session so the hardware silent setting applies.

## Choose a language

Use the globe on the welcome screen or **Settings → Language** at any time. System follows the device or browser language list, with English as the fallback. Choose English or 简体中文 to override it. Each installation or browser remembers its own choice.

The app name, permission alerts and system file picker follow the iOS language for the app. Changing the in-app language translates NetIsle’s own controls and demo labels. It preserves your device names, site names, service titles, task titles and addresses.

## Connect your own sites

- Connect Tailscale on the iPhone or computer first. NetIsle uses the addresses and routes already available to that system. It does not sign you into Tailscale or alter the tunnel, access controls or subnet routes.
- Add a device or import a JSON library from NetIsle 1.0 or 2.0. On iPhone you can also choose a Bonjour service advertised nearby. NetIsle supports 120 devices, 1–8 services per device and files up to 1 MB.
- Set a site and a primary host for each device. For remote access, use a unique Tailscale IP or a full MagicDNS hostname. Short names need an explicit address type. A service can have a different port on the Tailscale path.
- For existing subnet routes, label the second address as a subnet route. If two sites reuse a LAN address, give them distinct Tailscale targets. A missing or conflicting route puts the service on hold. A failed check never causes an automatic jump to another site.
- **Filter by site** controls the view. **Network path** selects your current network. With multiple sites or Tailscale targets, start in Away mode. Choose a site when physically there. NetIsle returns to Away on relaunch or after 3 minutes in the background.

## Read status and open services

A successful TCP connection is recorded as **Reachable**. Open the service separately to verify sign-in or content. Checks age after 3 minutes. Automatic checks are off initially and run only for main services in the current view while the client is active. Each path keeps up to 48 checks per service and 6,000 overall.

Open HTTP and HTTPS links in the browser. SSH, SMB, VNC and RDP need compatible apps. Copy a link or an SSH command from a service menu if necessary. Recent records the handoff request. For task snapshots, see the [read-only JSON format](../Web/README.md#read-only-tasks).

## Move a library

Export a JSON file from one client, move it privately and review the import on the other. The review skips identical devices and selects new ones. Choose each update explicitly. Matches use the site, primary host and full main service identity. Changing a target clears the affected history.

Exports contain plain-text addresses, services, paths and pins. They exclude check history, snapshots, recent items and language choice. Keep sensitive values out of names, addresses and paths. The app stores its library locally under iOS file protection, excludes it from cloud backup and offers **Lock when I leave**. Export before deleting the app.

## Build and test

Open [NetIsle.xcodeproj](../NetIsle.xcodeproj) in Xcode. The public project leaves the signing team blank. Use a simulator or your own signing identity and a unique bundle ID. The public build has a separate app sandbox. Use a private export to migrate an existing library.

See [Contributing](../CONTRIBUTING.md) for the build, checks and single-file export. Read the [security notes](../SECURITY.md) before using shared computers or transferring data.
