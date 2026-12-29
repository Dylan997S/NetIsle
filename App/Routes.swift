import Darwin
import Foundation

enum AddressRole: String, Codable, CaseIterable {
    case tailscale, subnet, backup
    var label: String {
        switch self {
        case .tailscale: "Tailscale"
        case .subnet: L("子网路由")
        case .backup: L("备用地址")
        }
    }
}

extension Host {
    // A useful address hint only. This says nothing about local VPN state or node identity.
    static func isTail(_ input: String) -> Bool {
        let h = normalize(input)
        if h.hasSuffix(".ts.net") { return true }
        var v4 = in_addr()
        if inet_pton(AF_INET, h, &v4) == 1 {
            return UInt32(bigEndian: v4.s_addr) >> 22 == 401
        }
        var v6 = in6_addr()
        guard inet_pton(AF_INET6, h, &v6) == 1 else { return false }
        return withUnsafeBytes(of: &v6) { $0.starts(with: [0xfd, 0x7a, 0x11, 0x5c, 0xa1, 0xe0]) }
    }
    static func tailCandidate(_ input: String) -> Bool {
        valid(input) && (isTail(input) || (!input.contains(".") && !input.contains(":")))
    }
    static func canonical(_ host: String) -> String {
        var addr = in6_addr()
        guard inet_pton(AF_INET6, host, &addr) == 1 else { return host }
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        guard inet_ntop(AF_INET6, &addr, &buffer, socklen_t(INET6_ADDRSTRLEN)) != nil else { return host }
        return String(cString: buffer)
    }
}

extension Device {
    var primaryIsTail: Bool { hostRole == .tailscale || Host.isTail(host) }
    var alternateRole: AddressRole { vpnRole ?? (Host.isTail(vpn) ? .tailscale : .backup) }
    var hasTail: Bool { primaryIsTail || !vpn.isEmpty && alternateRole != .backup }
    var inTail: Bool { useVPN && !vpn.isEmpty ? alternateRole != .backup : primaryIsTail }
    var routeKey: String {
        if useVPN && !vpn.isEmpty { return alternateRole.rawValue }
        return primaryIsTail ? "tailscale" : "lan"
    }
    var pathLabel: String { AddressRole(rawValue: routeKey)?.label ?? L("局域网") }
    var ipTitle: String { primaryIsTail ? "Tailscale" : L("局域网") }
    func resolved(_ s: Service) -> Service {
        var entry = s
        if inTail { entry.port = entry.tailPort ?? entry.port }
        return entry
    }
    func target(for s: Service) -> String { Host.display(address) + ":" + String(resolved(s).port) }
    func at(_ site: String?) -> Device {
        var d = self
        if let site {
            if group == site { d.useVPN = false } else { d.useVPN = !vpn.isEmpty && alternateRole != .backup }
        }
        return d
    }
    func matches(_ sample: Sample, service: Service) -> Bool {
        sample.device == id && sample.target == target(for: service)
            && (sample.service ?? primary.id) == service.id && (sample.route == nil || sample.route == routeKey)
    }
}

struct NetworkScope {
    let site: String?
    let multi: Bool
    private let repeated: Set<String>
    private let tailRepeats: Set<String>
    init(devices: [Device], site: String?) {
        self.site = site
        multi = devices.contains(where: \.hasTail) || Set(devices.map(\.group)).count > 1
        var hosts = [String: Set<String>]()
        var tail = [String: Set<String>]()
        for d in devices {
            hosts[Host.canonical(d.host), default: []].insert(d.group)
            if !d.vpn.isEmpty { hosts[Host.canonical(d.vpn), default: []].insert(d.group) }
            if d.primaryIsTail { tail[Host.canonical(d.host), default: []].insert(d.group) }
            if !d.vpn.isEmpty && d.alternateRole == .tailscale {
                tail[Host.canonical(d.vpn), default: []].insert(d.group)
            }
        }
        repeated = Set(hosts.filter { $0.value.count > 1 }.keys)
        tailRepeats = Set(tail.filter { $0.value.count > 1 }.keys)
    }
    func blocked(_ d: Device) -> String? {
        if d.routeKey == "subnet" && repeated.contains(Host.canonical(d.address)) {
            return L("不同地点的子网地址重复，请改用该节点独立的 Tailscale 地址或已配置的 4via6 地址。")
        }
        if d.routeKey == "tailscale" && tailRepeats.contains(Host.canonical(d.address)) {
            return L("不同地点使用了相同的 Tailscale 地址，请核对节点。")
        }
        if !d.inTail && (site != nil || multi) && d.group != site {
            return d.hasTail
                ? L("请切换至 Tailscale，或在到达{0}后选择该地点。", d.group) : L("未配置跨地点地址。请补充 Tailscale，或到达{0}后再连接。", d.group)
        }
        return nil
    }
}

struct Visit: Codable, Hashable, Identifiable {
    var device: UUID
    var service: UUID
    var date = Date()
    var id: String { device.uuidString + service.uuidString }
}
struct Entry: Identifiable, Hashable {
    let device: Device
    let service: Service
    var id: String { device.id.uuidString + service.id.uuidString }
    var target: String { device.target(for: service) }
}
struct Episode: Identifiable {
    let entry: Entry
    let first: Sample
    let last: Sample
    let count: Int
    let recovery: Sample?
    var id: UUID { first.id }
    var date: Date { (recovery ?? last).date }
    static func fold(_ newest: [Sample], into entry: Entry) -> [Episode] {
        var result = [Episode]()
        var failures: [Sample] = []
        func flush(_ end: Sample?) {
            guard let first = failures.first, let last = failures.last else { return }
            result.append(Episode(entry: entry, first: first, last: last, count: failures.count, recovery: end))
            failures.removeAll(keepingCapacity: true)
        }
        for sample in newest.reversed() {
            if let prior = failures.last, sample.date.timeIntervalSince(prior.date) > 180 { flush(nil) }
            if sample.outcome == .reachable { flush(sample) } else { failures.append(sample) }
        }
        flush(nil)
        return result.reversed()
    }
}
struct Tally {
    var ok = 0
    var trouble = 0
    var waiting = 0
    var held = 0
    var total: Int { ok + trouble + waiting + held }
    var filter: String {
        if trouble > 0 { return "异常" }
        if ok > 0 { return "可达" }
        return "待检测"
    }
    var title: String {
        if trouble > 0 { return ok > 0 ? L("部分异常") : L("入口异常") }
        if held > 0 { return L("待配置") }
        if waiting > 0 { return ok > 0 ? L("{0}/{1} 可达", ok, total) : L("待检测") }
        return L("可达")
    }
}
