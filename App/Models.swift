import Darwin
import Foundation

enum Hardware: String, CaseIterable, Codable, Identifiable {
    case router, nas, server, tower, mac, monitor, laptop, hub, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .router: L("路由器")
        case .nas: "NAS"
        case .server: L("服务器")
        case .tower: L("工作站")
        case .mac: L("迷你主机")
        case .monitor: L("台式机")
        case .laptop: L("笔记本")
        case .hub: L("交换机")
        case .other: L("其他")
        }
    }
    var initial: Service {
        switch self {
        case .router, .hub: Service(.https, title: L("管理后台"))
        case .nas: Service(.https, 5001, title: "DSM")
        case .tower, .monitor: Service(.rdp)
        case .mac, .laptop: Service(.vnc)
        case .server: Service(.ssh)
        case .other: Service(.https)
        }
    }
}

enum Transport: String, CaseIterable, Identifiable, Codable {
    case https, http, ssh, vnc, rdp, smb
    var id: String { rawValue }
    var port: Int {
        switch self {
        case .https: 443
        case .http: 80
        case .ssh: 22
        case .vnc: 5900
        case .rdp: 3389
        case .smb: 445
        }
    }
    var isWeb: Bool { self == .https || self == .http }
    var title: String {
        switch self {
        case .https: "HTTPS"
        case .http: "HTTP"
        case .ssh: L("SSH 终端")
        case .vnc: L("屏幕共享")
        case .rdp: L("远程桌面")
        case .smb: L("文件共享")
        }
    }
    var symbol: String {
        switch self {
        case .https, .http: "safari"
        case .ssh: "terminal"
        case .vnc: "rectangle.on.rectangle"
        case .rdp: "desktopcomputer"
        case .smb: "folder"
        }
    }
}

struct Service: Codable, Hashable, Identifiable {
    var id = UUID()
    var kind: Transport
    var port: Int
    var title: String
    var path: String
    var pinned: Bool?
    var tailPort: Int?
    var taskPath: String?
    init(_ kind: Transport, _ port: Int? = nil, title: String = "", path: String = "") {
        self.kind = kind
        self.port = port ?? kind.port
        self.title = title
        self.path = path
    }
    var label: String { title.isEmpty ? kind.title : title }
    var subtitle: String { "\(kind.rawValue.uppercased()) · \(port)\(path)" }
    func link(_ host: String) -> URL? {
        guard Host.valid(host), (1...65535).contains(port), Self.validPath(path, for: kind) else { return nil }
        var parts = URLComponents()
        if kind == .rdp {
            let target = "s:\(Host.display(host)):\(port)"
            let value =
                target.addingPercentEncoding(
                    withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: ".-"))) ?? ""
            return URL(string: "rdp://full%20address=\(value)")
        } else {
            parts.scheme = kind.rawValue
            parts.host = Host.display(host)
            if port != kind.port { parts.port = port }
            parts.path = path
        }
        return parts.url
    }
    func copyTarget(_ host: String) -> String {
        switch kind {
        case .ssh: port == 22 ? "ssh \(host)" : "ssh -p \(port) \(host)"
        case .rdp: "\(Host.display(host)):\(port)"
        default: link(host)?.absoluteString ?? host
        }
    }
    static func validPath(_ path: String, for kind: Transport) -> Bool {
        if path.isEmpty { return true }
        guard kind.isWeb || kind == .smb, path.hasPrefix("/"), !path.hasPrefix("//"), path.count <= 256,
            !path.contains(".."), path.safeText
        else { return false }
        return path.rangeOfCharacter(from: CharacterSet(charactersIn: "?&#@\\%")) == nil
    }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var safeText: Bool {
        unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) && !$0.properties.isBidiControl }
    }
}
enum Host {
    static func display(_ host: String) -> String { host.contains(":") ? "[\(host)]" : host }
    static func normalize(_ host: String) -> String {
        var text = host.clean.lowercased()
        if text.hasPrefix("["), text.hasSuffix("]") { text = String(text.dropFirst().dropLast()) }
        if text.hasSuffix("."), !text.contains(":") { text.removeLast() }
        return text
    }
    static func valid(_ host: String) -> Bool {
        guard !host.isEmpty, host.utf8.count <= 253, host == normalize(host), host.safeText else { return false }
        var v6 = in6_addr()
        if inet_pton(AF_INET6, host, &v6) == 1 {
            let canonical = Host.canonical(host)
            return canonical != "::" && !canonical.hasPrefix("ff") && !canonical.hasPrefix("::ffff:")
                && !canonical.hasPrefix("fe80:")
        }
        var v4 = in_addr()
        if inet_pton(AF_INET, host, &v4) == 1 {
            let parts = host.split(separator: ".")
            guard parts.count == 4, parts.allSatisfy({ $0 == "0" || $0.first != "0" }) else { return false }
            return (1...223).contains(Int(parts[0]) ?? 0) && !host.hasSuffix(".255")
        }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.last?.contains(where: { $0.isLetter }) == true else { return false }
        return labels.allSatisfy { part in
            (1...63).contains(part.utf8.count) && part.first != "-" && part.last != "-" && !part.hasPrefix("0x")
                && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }
    static func parseLink(_ text: String) -> (String, Service)? {
        guard let parts = URLComponents(string: text.clean),
            let raw = parts.scheme?.lowercased(), let kind = Transport(rawValue: raw),
            let host = parts.host.map(normalize), valid(host),
            parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
            !text.contains("\\"), parts.url != nil,
            Service.validPath(parts.path, for: kind)
        else { return nil }
        let service = Service(kind, parts.port, path: parts.path)
        guard service.link(host) != nil else { return nil }
        return (host, service)
    }
}

struct Device: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var hardware: Hardware
    var group: String
    var host: String
    var vpn = ""
    var useVPN = false
    var vpnRole: AddressRole?
    var hostRole: AddressRole?
    var favorite = true
    var services: [Service]
    var address: String { useVPN && !vpn.isEmpty ? vpn : host }
    var primary: Service { services[0] }
    var identity: String {
        [group, host, String(primary.port), primary.kind.rawValue, primary.path].joined(separator: "\u{1f}")
    }
    var target: String { target(for: primary) }

    mutating func standardize() {
        name = name.clean
        group = group.clean
        host = Host.normalize(host)
        vpn = Host.normalize(vpn)
        if vpn.isEmpty {
            useVPN = false
            vpnRole = nil
        }
        for i in services.indices {
            services[i].title = services[i].title.clean
            services[i].path = services[i].path.clean
            if let raw = services[i].taskPath { services[i].taskPath = raw.clean.isEmpty ? nil : raw.clean }
        }
    }
    var issue: String? {
        guard (1...32).contains(name.count), name.safeText else { return L("请填写 1 至 32 个字符的设备名称。") }
        guard (1...16).contains(group.count), group.safeText else { return L("请填写 1 至 16 个字符的分组名称。") }
        guard Host.valid(host) else { return L("请填写有效的 IP 地址或主机名，不含账号、端口和路径。") }
        guard
            vpn.isEmpty || (Host.valid(vpn) && (Host.canonical(vpn) != Host.canonical(host) || vpnRole == .subnet))
        else { return L("第二个地址无效或与主地址重复。") }
        guard hostRole == nil || hostRole == .tailscale, hostRole != .tailscale || Host.tailCandidate(host),
            vpnRole != .tailscale || Host.tailCandidate(vpn)
        else { return L("请填写 Tailscale 地址或 MagicDNS 名称。子网地址请选「子网路由」。") }
        var altUnique = Set<String>()
        guard (1...8).contains(services.count), Set(services.map(\.id)).count == services.count else {
            return L("每台设备需保留 1 至 8 个独立入口。")
        }
        var unique = Set<String>()
        for item in services {
            guard item.title.safeText, item.title.count <= 24 else { return L("入口名称最多 24 个字符。") }
            guard (1...65535).contains(item.port) else { return L("端口范围为 1 至 65535。") }
            if let task = item.taskPath,
                item.kind != .https || task.isEmpty || !Service.validPath(task, for: .https)
            {
                return L("只读任务路径需要 HTTPS，且以 / 开头，不含参数或账号。")
            }
            if let port = item.tailPort, !(1...65535).contains(port) { return L("Tailscale 端口范围为 1 至 65535。") }
            var alt = item
            alt.port = item.tailPort ?? item.port
            guard let altLink = alt.link(vpn.isEmpty ? host : vpn),
                altUnique.insert(altLink.absoluteString).inserted
            else { return L("请检查路径或重复的 Tailscale 入口。") }
            guard let url = item.link(host) else { return L("路径应以 / 开头，请去掉查询参数、账号或片段。") }
            guard unique.insert(url.absoluteString).inserted else { return L("同一入口已存在，请修改或移除重复项。") }
        }
        return nil
    }
}

enum Outcome: String, Codable {
    case reachable, timeout, refused, noRoute, dns, denied, failed
    var title: String {
        switch self {
        case .reachable: L("可达")
        case .timeout: L("超时")
        case .refused: L("被拒绝")
        case .noRoute: L("网络不通")
        case .dns: L("解析失败")
        case .denied: L("权限受限")
        case .failed: L("连接失败")
        }
    }
    var hint: String {
        switch self {
        case .reachable: L("这个入口已接受 TCP 连接。登录和服务内容需打开后确认。")
        case .timeout: L("未及时收到回应。请核对 Wi-Fi、VPN、地址和端口，设备可能在休眠。")
        case .refused: L("对端拒绝了连接。请检查服务是否开启，以及端口是否正确。")
        case .noRoute: L("当前没有可用路径。请检查网络或切换到可用的备用地址。")
        case .dns: L("无法解析主机名。可改用 IP 地址，或检查本地 DNS。")
        case .denied: L("请在 iPhone 设置中允许网屿访问本地网络，再重试。")
        case .failed: L("本次连接未成功，请核对地址、服务与网络权限。")
        }
    }
}

struct Sample: Codable, Identifiable, Equatable {
    var id = UUID()
    var device: UUID
    var target: String
    var date = Date()
    var outcome: Outcome
    var ms: Int?
    var service: UUID?
    var route: String?
    func fresh(at now: Date) -> Bool { (0..<180).contains(now.timeIntervalSince(date)) }
}

struct Archive: Codable {
    var version = 2
    var devices: [Device]
    static let limit = 120
    static let byteLimit = 1_048_576
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.byteLimit else { throw Notice(L("文件超过 1 MB，请缩短部分入口路径。")) }
        return data
    }
    static func read(_ data: Data) throws -> Archive {
        guard data.count <= byteLimit else { throw Notice(L("清单不能超过 1 MB。")) }
        guard var a = try? JSONDecoder().decode(Archive.self, from: data), [1, 2].contains(a.version),
            (1...limit).contains(a.devices.count)
        else { throw Notice(L("请选择网屿导出的 JSON 清单，最多 120 台设备。")) }
        for i in a.devices.indices {
            a.devices[i].standardize()
            if let issue = a.devices[i].issue { throw Notice(L("第 {0} 台设备：{1}", i + 1, issue)) }
            a.devices[i].id = UUID()
        }
        return a
    }
    // Update candidates are matched by location, host and the complete primary entry.
    // An untrusted UUID alone can never choose a device to replace.
    func changes(to saved: [Device]) -> [Device] {
        additions(to: []).compactMap { incoming in
            guard let old = saved.first(where: { $0.identity == incoming.identity }) else { return incoming }
            var copy = incoming
            copy.id = old.id
            copy.useVPN = old.useVPN && !incoming.vpn.isEmpty
            for i in copy.services.indices {
                let s = copy.services[i]
                if let p = old.services.first(where: { $0.kind == s.kind && $0.port == s.port && $0.path == s.path }
                ) {
                    copy.services[i].id = p.id
                    if (p.pinned ?? false) == (s.pinned ?? false) { copy.services[i].pinned = p.pinned }
                }
            }
            return copy == old ? nil : copy
        }
    }
    func additions(to saved: [Device]) -> [Device] {
        var keys = Set(saved.map(\.identity))
        return devices.filter { keys.insert($0.identity).inserted }
    }
}

struct Notice: LocalizedError, Identifiable {
    let id = UUID()
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

extension Device {
    static func diagrams(_ items: [Device]) -> [[Device]] {
        guard items.count > 5 || Set(items.map(\.group)).count > 1 else { return [items] }
        let sorted = items.sorted { $0.favorite && !$1.favorite }
        let groups = sorted.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return groups.flatMap { g -> [[Device]] in
            let members = sorted.filter { $0.group == g }
            guard let pivot = members.first(where: { $0.hardware == .router }) ?? members.first else { return [] }
            let others = members.filter { $0.id != pivot.id }
            if others.isEmpty { return [[pivot]] }
            return stride(from: 0, to: others.count, by: 4).map { i in [pivot] + others[i...].prefix(4) }
        }
    }
}
