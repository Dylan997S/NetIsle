# NetIsle 2.2.0 · Web console

[简体中文](使用说明.md)

Use this console on the computer that has access to your devices. The browser talks to a local Node service on the same machine.

## Open NetIsle

On macOS, keep this folder together and open **Open NetIsle.command**. Node.js 22 or later must already be available. The console opens at [127.0.0.1:47852](http://127.0.0.1:47852/). Keep the terminal open while using it. Press Control + C in that window to stop.

On another computer with Node.js 22 or later, run the following command in this folder and use the local URL printed at startup. No npm packages are required.

```sh
node server.cjs
```

Choose **Explore demo** to work with isolated sample devices. The separate `NetIsle-Showcase.html` file in the release works offline with fictional devices only. It uses its own preference keys. TCP checks, the Tailscale client check and live task fetches require the full console.

## Interface sounds

Switching routes and saving changes can play a brief sound. Refreshes, activity updates and failed saves stay silent. Turn off **Settings → Interface sounds** for this browser. Sound depends on browser playback permissions. No external files or audio service are required.

## Switch languages

Choose the globe on the welcome screen or desktop sidebar. On any screen size, open **Settings → Language**. System follows the browser’s preferred languages. English and 简体中文 are manual choices. A manual choice is remembered in this browser when storage is available.

Only interface and demo labels change. Your own site names, device names, task titles and service labels remain as entered. JSON exports do not include the language preference.

## Everyday use

- **Add device** opens a form for the device name, site, address and services. Save at least one service. Star the device for Favorites, and pin a service for Shortcuts.
- **Find a device or service** searches all sites. Use Command + K or Control + K from the main window. In Devices, filter by site, device type or status.
- Select the network path to choose **Away** or your current site. A site filter changes what you see. It does not move you to that network.
- **Activity** groups consecutive failures and shows recoveries. Recent lists handoffs. Open the destination app to confirm an actual session.
- In Settings, export a file for iPhone or import a file from either client. Exact copies are skipped. Review replacements individually. The limit is 120 devices, 1–8 services each and a 1 MB file.

## Tailscale and separate sites

Connect Tailscale on this computer first. Use a unique node address or full MagicDNS name for each device, either as the main address or alongside a LAN address. Identify short names explicitly. You can give each service a separate Tailscale port.

Select a subnet route only if it is already configured. For overlapping sites, use unique node addresses or an existing 4via6 mapping. Ambiguous or missing remote paths stay on hold. NetIsle never changes your routes or access rules.

Multi-site and Tailscale libraries default to Away on first import, reload or after 3 minutes in the background. Selecting your current site prefers LAN there and Tailscale elsewhere. A Tailscale label identifies the chosen target. The optional client check reads the local client state without listing peers. Neither establishes that a particular service is available.

## Checks and data

Checks use saved services. A successful TCP connection confirms reachability at the moment of the check. Results become stale after 3 minutes. Automatic checks start off and apply only to main services in view while the page is active. Each service keeps up to 48 results per path, with 6,000 overall.

HTTP asks for confirmation before opening. HTTPS opens in a browser. SSH, RDP, VNC and SMB need compatible apps. Copy the target if a browser handoff fails. Do not enter passwords or tokens into device names or paths. Your browser and external apps handle their own sessions.

The default macOS library is `~/Library/Application Support/IsleConsoleV2/library.json`. Use one console process for a library. Multiple tabs can exchange revision updates. If a change arrives during editing, save any work you need and reload. Keep a private copy of your exports. They contain unencrypted device addresses and service configuration, without history, task content or recent handoffs.

## Read-only tasks

For an HTTPS service that already provides a snapshot, enter a path such as `/isle/task.json`. Select **Fetch snapshot**, review the host and port, then choose **Fetch once**. Live task reads are manual. The console does not execute commands or submit credentials.

```json
{
  "title": "VM snapshot",
  "state": "running",
  "percent": 68,
  "updatedAt": "2026-12-28T12:30:00Z"
}
```

Use a fresh ISO 8601 timestamp with seconds. The example is static. Valid states are `running`, `done`, `paused` and `failed`. The optional percentage is an integer from 0 to 100. The same host and port must return HTTP 200 over trusted HTTPS with `application/json`, up to 16 KB. Redirects are rejected. Snapshots older than 3 minutes appear as history.
