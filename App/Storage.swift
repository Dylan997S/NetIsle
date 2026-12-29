import Foundation

struct SavedData: Codable {
    var devices: [Device] = []
    var samples: [Sample] = []
    var selectedGroup: String?
    // nil is the original, single-LAN setup. "" is explicit away mode.
    var localSite: String?
    var visits: [Visit]?
    var briefs: [BriefRecord]?

    mutating func record(_ original: Sample) {
        guard let device = devices.first(where: { $0.id == original.device }),
            let service = device.services.first(where: { $0.id == (original.service ?? device.primary.id) }),
            device.matches(original, service: service)
        else { return }
        var sample = original
        sample.service = service.id
        sample.route = device.routeKey
        samples.insert(sample, at: 0)
        var count = 0
        samples.removeAll { row in
            guard row.device == sample.device, row.service == service.id, row.target == sample.target,
                row.route == sample.route
            else { return false }
            count += 1
            return count > 48
        }
        if samples.count > 6000 { samples.removeLast(samples.count - 6000) }
    }
    mutating func recordOpen(_ entry: Entry) {
        let visit = Visit(device: entry.device.id, service: entry.service.id)
        visits = [visit] + Array((visits ?? []).filter { $0.id != visit.id }.prefix(15))
    }
    func validate() throws {
        guard devices.count <= Archive.limit, devices.allSatisfy({ $0.issue == nil }),
            Set(devices.map(\.id)).count == devices.count, Set(devices.map(\.identity)).count == devices.count
        else { throw Notice(L("设备清单存在无效数据。")) }
    }
    mutating func reconcile() {
        if let name = selectedGroup, !devices.contains(where: { $0.group == name }) { selectedGroup = nil }
        guard !devices.isEmpty else {
            localSite = nil
            return
        }
        let hasSites = NetworkScope(devices: devices, site: localSite).multi
        if localSite == nil && hasSites
            || (localSite?.isEmpty == false && !devices.contains(where: { $0.group == localSite }))
        {
            setSite("")
        } else if let localSite {
            for i in devices.indices where devices[i].group != localSite && !devices[i].inTail {
                devices[i] = devices[i].at(localSite)
            }
        }
    }
    mutating func migrate() throws {
        try validate()
        // 1.x samples belong only to the then-primary service and its exact address.
        let table = Dictionary(uniqueKeysWithValues: devices.map { ($0.id, $0) })
        samples = samples.compactMap { s in
            guard let d = table[s.device] else { return nil }
            if s.service != nil { return s }
            var sample = s
            for alt in [false, true] where !alt || !d.vpn.isEmpty {
                var route = d
                route.useVPN = alt
                if route.target == s.target {
                    sample.service = d.primary.id
                    sample.route = route.routeKey
                    return sample
                }
            }
            return nil
        }
        reconcile()
    }
    // A selected LAN is a temporary statement about where the owner is.
    // Returning to the app cannot prove they are still on the same network.
    @discardableResult
    mutating func resumeAway() -> Bool {
        guard let site = localSite, !site.isEmpty, NetworkScope(devices: devices, site: site).multi else {
            return false
        }
        setSite("")
        return true
    }
    mutating func setSite(_ site: String) {
        localSite = site
        devices = devices.map { $0.at(site) }
    }
    mutating func replace(_ d: Device) {
        guard let index = devices.firstIndex(where: { $0.id == d.id }) else {
            devices.append(d)
            return
        }
        let old = devices[index]
        let sameDevice =
            old.host == d.host && old.group == d.group && old.vpn == d.vpn
            && old.hostRole == d.hostRole && old.vpnRole == d.vpnRole
        let keep = Set(
            d.services.compactMap { service -> UUID? in
                guard sameDevice, let former = old.services.first(where: { $0.id == service.id }),
                    former.kind == service.kind, former.port == service.port, former.path == service.path,
                    former.tailPort == service.tailPort
                else { return nil }
                return service.id
            })
        samples.removeAll { $0.device == d.id && !keep.contains($0.service ?? old.primary.id) }
        visits?.removeAll { $0.device == d.id && !keep.contains($0.service) }
        briefs?.removeAll { record in
            guard record.device == d.id else { return false }
            let before = old.services.first { $0.id == record.service }?.taskPath
            let after = d.services.first { $0.id == record.service }?.taskPath
            return !keep.contains(record.service) || before != after
        }
        devices[index] = d
    }

    mutating func relabelDemo(filter: String?) -> String? {
        let source = Self.demoLibrary(includeHistory: false)
        var names: [String: String] = [:]
        for index in devices.indices {
            guard
                let item = source.devices.first(where: {
                    $0.host == devices[index].host && $0.vpn == devices[index].vpn
                })
            else { continue }
            names[devices[index].group] = item.group
            devices[index].group = item.group
            devices[index].name = item.name
            if let title = source.briefs?.first(where: { $0.device == item.id })?.brief.title,
                let position = briefs?.firstIndex(where: { $0.device == devices[index].id })
            {
                briefs?[position].brief.title = title
            }
        }
        localSite = localSite.map { names[$0] ?? $0 }
        selectedGroup = selectedGroup.map { names[$0] ?? $0 }
        return filter.map { names[$0] ?? $0 }
    }

    static var example: SavedData { demoLibrary(includeHistory: true) }

    private static func demoLibrary(includeHistory: Bool) -> SavedData {
        func pinned(_ s: Service) -> Service {
            var s = s
            s.pinned = true
            return s
        }
        var devices: [Device] = [
            Device(
                name: L("港湾 NAS"), hardware: .nas, group: L("港湾"), host: "192.0.2.4", vpn: "100.64.10.4",
                useVPN: true,
                services: [pinned(Service(.https, 5001, title: "DSM")), Service(.smb), Service(.ssh)]),
            Device(
                name: "Atlas PVE", hardware: .server, group: L("港湾"), host: "192.0.2.16", vpn: "100.64.10.16",
                useVPN: true,
                services: [pinned(Service(.https, 8006, title: "Proxmox")), Service(.ssh)]),
            Device(
                name: L("港湾路由"), hardware: .router, group: L("港湾"), host: "192.0.2.1", vpn: "100.64.10.1",
                useVPN: true,
                services: [Service(.https, title: "Router UI"), Service(.ssh)]),
            Device(
                name: "Pixel Tower", hardware: .tower, group: L("工作室"), host: "198.51.100.28", vpn: "100.64.20.28",
                useVPN: true,
                services: [pinned(Service(.rdp)), Service(.ssh)]),
            Device(
                name: L("山屋 NAS"), hardware: .nas, group: L("山屋"), host: "192.0.2.4", vpn: "100.64.30.4",
                useVPN: true,
                services: [Service(.ssh), Service(.https, 5001, title: "DSM"), pinned(Service(.smb))]),
            Device(
                name: "Tide Mini", hardware: .mac, group: L("山屋"), host: "192.0.2.10",
                vpn: "100.64.30.10",
                useVPN: true,
                services: [Service(.vnc), Service(.ssh)]),
            Device(
                name: L("山屋网关"), hardware: .router, group: L("山屋"), host: "192.0.2.1", vpn: "100.64.30.1",
                useVPN: true,
                favorite: false,
                services: [Service(.https, title: "Router UI"), Service(.ssh)]),
            Device(
                name: "DriftBook", hardware: .laptop, group: L("工作室"), host: "198.51.100.36", vpn: "100.64.20.36",
                useVPN: true, favorite: false,
                services: [Service(.vnc), Service(.ssh)]),
        ]
        devices[0].services[0].taskPath = "/isle/backup.json"
        devices[1].services[0].taskPath = "/isle/task.json"
        let now = Date()
        var data = SavedData(devices: devices, localSite: "")
        data.briefs = [
            BriefRecord(
                Entry(device: devices[1], service: devices[1].primary),
                TaskBrief(title: L("虚拟机快照"), state: .running, percent: 68, updatedAt: now.addingTimeInterval(-26))),
            BriefRecord(
                Entry(device: devices[0], service: devices[0].primary),
                TaskBrief(title: L("相册备份"), state: .done, percent: 100, updatedAt: now.addingTimeInterval(-57))),
        ]
        guard includeHistory else { return data }
        for j in (0..<24).reversed() {
            for (i, item) in devices.enumerated() {
                for (k, s) in item.services.enumerated() {
                    let failed =
                        k == 0
                        && ((i == 4 && j < 3) || (i == 1 && (7...9).contains(j))
                            || (i == 6 && (15...16).contains(j)))
                    let ms =
                        [8, 12, 9, 19, 24, 26, 25, 16][i] + Int(4 * abs(sin(Double(j + i + k))))
                        + (j % 7 == 4 ? 9 : 0)
                    data.samples.insert(
                        Sample(
                            device: item.id, target: item.target(for: s),
                            date: now.addingTimeInterval(-Double(j * 60 + 14 - i - k)),
                            outcome: failed ? .timeout : .reachable,
                            ms: failed ? nil : ms, service: s.id, route: item.routeKey), at: 0)
                }
            }
        }
        data.samples.sort { $0.date > $1.date }
        data.visits = [(1, 0), (5, 0), (4, 1), (3, 1)].enumerated().map { n, pair in
            Visit(
                device: devices[pair.0].id, service: devices[pair.0].services[pair.1].id,
                date: now.addingTimeInterval(-Double(n * 410 + 45)))
        }
        return data
    }
}
