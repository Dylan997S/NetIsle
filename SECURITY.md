# Security and privacy

## Report privately

For sensitive findings, use **Security → Report a vulnerability** in the upstream GitHub repository when available. If the option is unavailable, request a private channel without posting technical details. Include the app version, the affected client, expected behavior and a minimal example using invented data. Please keep personal exports, addresses, screenshots of live systems, logs, signing identities and credentials out of issues and pull requests.

Fixes target the latest release. There is no independent security audit or service-level commitment.

## What runs where

- The **downloadable showcase** contains fictional devices. It has no server, inventory import, export or live device access. Browser preferences use dedicated keys. Opening the full console's demo is a separate in-app action.
- The **web console** is a local process for a trusted, single-user computer. It binds to `127.0.0.1` and checks the expected host and browser origin. The API uses a custom request header. Any process running locally may still be able to call it. There is no account-based access control. Do not share this port through a proxy, tunnel, LAN listener or Tailscale Serve. Stop the process when finished.
- The **iPhone app** keeps its library under iOS data protection, excludes it from cloud backup and offers a lock on leaving. Consider other copies such as screenshots, exports and clipboard contents separately.
- **Your network** provides routing, identity and authorization. Connect your own Tailscale client and verify the site before choosing LAN. An optional local client-state check does not prove a specific route or peer identity. Review the destination before opening an external client. TCP success alone says nothing about credentials or data integrity.
- **Saved services** are checked only according to the operations you select. Automatic checks are off initially. A task snapshot uses a manually confirmed HTTPS request to the selected service and does not follow redirects. Use read-only endpoints on systems you administer. HTTP is unencrypted.

## Treat the library as private

Only import inventories you trust. Review each new or changed device, the service paths and the intended network before checking or opening it. Names, hosts, ports, pinned services and paths may be sensitive. Do not put passwords, access tokens or private keys in any field. Sign in using a trusted client.

The web library is stored as JSON. Its default location is `~/Library/Application Support/IsleConsoleV2/library.json`. Keep the directory in private storage. The server writes a replacement file under restrictive permissions on POSIX systems and checks the file type. A browser's local data, operating system backups and external applications have their own retention policies.

Exports are **plain text**. Transfer them privately, keep backups you control and remove unwanted copies. For screenshots, switch to the sample library first. Check the entire frame including status bars and other windows.

## 给中文用户

如发现安全问题，请优先使用项目页的「Security → Report a vulnerability」私下提交。入口不可用时，只公开请求私下联系的方式。请用虚构设备复现，避免公开真实清单、网络地址、截图、日志、密钥和签名资料。

网页控制台只适合可信的单用户电脑。本机程序仍可能访问接口。请勿把端口转发到局域网、隧道或公网。已有的 Tailscale 连接和系统访问规则决定实际权限。切换地点后先复核目标，检测通过只表示当时能建立 TCP 连接。

导出文件为明文。只导入可信文件，逐项确认地址和路径，账号密码由目标客户端管理。公开演示请用随发行版提供的 `NetIsle-Showcase.html`。
