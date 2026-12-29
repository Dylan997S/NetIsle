import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers

struct DeviceFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var bytes: Data
    init(_ archive: Archive) throws { bytes = try archive.encoded() }
    init(configuration: ReadConfiguration) throws { bytes = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

enum Tab: Int, CaseIterable { case home, devices, activity, settings }
enum Panel: Identifiable {
    case create
    case edit(Device)
    case review(Archive)
    case confirmHTTP(Entry, URL)
    case routes
    case handoff(Entry)
    case tasks
    case confirmTask(Entry)
    case fallback(Service, String)
    case group
    var id: String {
        switch self {
        case .create: "create"
        case .routes: "routes"
        case .handoff: "handoff"
        case .tasks: "tasks"
        case .confirmTask: "confirmTask"
        case .edit(let d): d.id.uuidString
        case .review: "review"
        case .confirmHTTP: "confirm"
        case .fallback: "fallback"
        case .group: "group"
        }
    }
}

@MainActor @Observable final class Library {
    private var disk = SavedData()
    private var example: SavedData?
    private var file: URL?
    private(set) var loadFailed = false
    var demo: Bool { example != nil }
    var devices: [Device] { example?.devices ?? disk.devices }
    var samples: [Sample] { example?.samples ?? disk.samples }
    private(set) var scope = NetworkScope(devices: [], site: nil)
    private var byDevice = [UUID: [Sample]]()
    private func reindex() {
        scope = NetworkScope(devices: devices, site: example?.localSite ?? disk.localSite)
        byDevice = Dictionary(grouping: samples, by: \.device)
    }
    var siteLabel: String {
        guard let site = scope.site else { return L("局域网") }
        return site.isEmpty ? "Tailscale" : site + L(" · 本地")
    }
    var visits: [Visit] { if let example { example.visits ?? [] } else { disk.visits ?? [] } }
    func entries(_ items: [Device]) -> [Entry] {
        items.flatMap { d in d.services.map { Entry(device: d, service: $0) } }
    }
    var pins: [Entry] { entries(current).filter { $0.service.pinned == true } }
    var recent: [Entry] {
        visits.compactMap { v in
            guard let device = current.first(where: { $0.id == v.device }),
                let s = device.services.first(where: { $0.id == v.service })
            else { return nil }
            return Entry(device: device, service: s)
        }
    }
    var current: [Device] { devices.filter { group == nil || $0.group == group } }
    var groups: [String] { devices.map(\.group).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    var group: String?
    var tab: Tab = .home
    var deviceFilter = "全部"
    var deviceSearch = ""
    var deviceType: Hardware?
    func showDevices(_ filter: String = "全部") {
        resetSearch()
        deviceFilter = filter
        tab = .devices
    }
    func resetSearch() {
        deviceFilter = "全部"
        deviceSearch = ""
        deviceType = nil
    }
    var panel: Panel?
    var importing = false
    var exporting = false
    var exported: DeviceFile?
    var notice: Notice?
    var toast: String?
    var now = Date()
    var locked = false
    var authenticating = false
    var lockEnabled: Bool { UserDefaults.standard.bool(forKey: "privateLock") }
    var interval = UserDefaults.standard.integer(forKey: "autoSeconds") {
        didSet { UserDefaults.standard.set(interval, forKey: "autoSeconds") }
    }
    var active = true
    private(set) var checking = Set<UUID>()
    private var batch: Task<Void, Never>?
    private var batchID = UUID()
    private var toastTask: Task<Void, Never>?
    private var briefTask: Task<Void, Never>?
    private(set) var reading: Entry?
    @ObservationIgnored var lastAutomatic = Date()

    init(url: URL? = nil, inMemory: Bool = false) {
        if inMemory { return }
        locked = UserDefaults.standard.bool(forKey: "privateLock")
        do {
            if let url {
                file = url
            } else {
                var dir = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                dir.appendPathComponent("IsleData", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try dir.setResourceValues(values)
                file = dir.appendingPathComponent("library.json")
            }
            if let file, FileManager.default.fileExists(atPath: file.path) {
                var read = try JSONDecoder().decode(SavedData.self, from: Data(contentsOf: file))
                try read.migrate()
                read.resumeAway()
                disk = read
                reindex()
                if let name = read.selectedGroup, groups.contains(name) { group = name }
            }
        } catch {
            loadFailed = true
            notice = Notice(L("无法读取本地清单，已暂停写入以保留原文件。请解锁手机并重新打开网屿。"))
        }
    }
    private(set) var language = NetIsleLanguage.stored
    func chooseLanguage(_ option: NetIsleLanguage) {
        guard language != option else { return }
        let previous = language.resolved()
        UserDefaults.standard.set(option.rawValue, forKey: NetIsleLanguage.key)
        language = option
        toast = nil
        guard option.resolved() != previous, var demoData = example else { return }
        // Relabel the in-memory fixture only. Real names, sites and service titles are user data.
        group = demoData.relabelDemo(filter: group)
        example = demoData
        reindex()
    }

    func toggleDemo() {
        stop()
        group = demo ? disk.selectedGroup : nil
        resetSearch()
        tab = .home
        example = demo ? nil : .example
        reindex()
        now = Date()
        lastAutomatic = now
    }
    func changeGroup(_ name: String?) {
        if !checking.isEmpty || reading != nil { stop() }
        if !demo && disk.selectedGroup != name {
            var next = disk
            next.selectedGroup = name
            do { try write(next) } catch { notice = Notice(L("地点选择未能保存。")) }
        }
        group = name
        resetSearch()
        panel = nil
        lastAutomatic = Date()
    }
    func history(_ item: Device, _ service: Service? = nil) -> [Sample] {
        let s = service ?? item.primary
        return (byDevice[item.id] ?? []).filter { item.matches($0, service: s) }
    }
    func last(_ item: Device, _ service: Service? = nil) -> Sample? {
        let s = service ?? item.primary
        return byDevice[item.id]?.first { item.matches($0, service: s) }
    }
    func status(_ item: Device, _ service: Service? = nil) -> Sample? {
        guard scope.blocked(item) == nil, let last = last(item, service), demo || last.fresh(at: now) else {
            return nil
        }
        return last
    }
    func tally(_ items: [Device]) -> Tally {
        var tally = Tally()
        for item in items {
            if scope.blocked(item) != nil {
                tally.held += item.services.count
                continue
            }
            for s in item.services {
                if let r = status(item, s) {
                    if r.outcome == .reachable { tally.ok += 1 } else { tally.trouble += 1 }
                } else {
                    tally.waiting += 1
                }
            }
        }
        return tally
    }
    var taskEntries: [Entry] { entries(current).filter { $0.service.taskPath != nil } }
    func brief(_ entry: Entry) -> TaskBrief? {
        let records = demo ? example?.briefs : disk.briefs
        return records?.first(where: { $0.matches(entry) })?.brief
    }
    func requestBrief(_ e: Entry) {
        if demo {
            message(L("演示任务不访问网络"))
            return
        }
        if let reason = scope.blocked(e.device) {
            notice = Notice(reason)
            return
        }
        guard active, !locked, reading == nil, devices.contains(e.device), e.device.services.contains(e.service),
            e.taskURL != nil
        else { return }
        panel = .confirmTask(e)
    }
    func readBrief(_ e: Entry) {
        guard !demo, active, !locked, reading == nil, scope.blocked(e.device) == nil, devices.contains(e.device),
            e.device.services.contains(e.service)
        else { return }
        reading = e
        briefTask = Task {
            defer {
                if !Task.isCancelled {
                    reading = nil
                    briefTask = nil
                }
            }
            do {
                let snapshot = try await ReadOnlyDocument().fetch(e)
                guard !Task.isCancelled, !demo, active, !locked, devices.contains(e.device),
                    scope.blocked(e.device) == nil
                else { return }
                let record = BriefRecord(e, snapshot)
                var next = disk
                next.briefs = [record] + (next.briefs ?? []).filter { $0.id != record.id }
                now = Date()
                try write(next)
                message(L("已读取任务摘要"))
            } catch {
                if !Task.isCancelled { notice = Notice(L("无法读取任务摘要。请检查可信 HTTPS 来源与 JSON 格式，之前的记录已保留。")) }
            }
        }
    }
    var alerts: [Entry] {
        entries(current).filter { e in
            guard let s = status(e.device, e.service) else { return false }
            return s.outcome != .reachable
        }
    }
    func alternative(_ entry: Entry) -> Service? {
        let up = entry.device.services.filter {
            $0.id != entry.service.id && status(entry.device, $0)?.outcome == .reachable
        }
        return up.first { $0.kind == .https } ?? up.first
    }
    var episodes: [Episode] {
        entries(current).flatMap { e in Episode.fold(history(e.device, e.service), into: e) }.sorted {
            $0.date > $1.date
        }
    }
    var reachable: Int { current.filter { tally([$0]).filter == "可达" }.count }
    var issues: Int { current.filter { tally([$0]).trouble > 0 }.count }
    func switchSite(_ name: String) {
        guard name.isEmpty || groups.contains(name) else { return }
        let pathChanged = scope.site != name
        stop()
        var next = example ?? disk
        next.setSite(name)
        do {
            if demo {
                example = next
                reindex()
            } else {
                try write(next)
            }
            lastAutomatic = Date()
            now = Date()
            panel = nil
            if pathChanged { InterfaceSounds.shared.play(.route) }
            message(name.isEmpty ? L("仅使用跨地点地址") : L("已选地点 · {0}", name))
        } catch { notice = Notice(L("路径未能保存。")) }
    }
    func select(_ d: Device, alternative: Bool) {
        var copy = d
        copy.useVPN = alternative
        if let why = scope.blocked(copy) {
            notice = Notice(why)
            return
        }
        if d.useVPN != alternative { commitAction(copy, cue: .route) }
    }
    func pin(_ entry: Entry) {
        var d = entry.device
        guard let i = d.services.firstIndex(of: entry.service) else { return }
        d.services[i].pinned = d.services[i].pinned != true
        commitAction(d, cue: .saved)
    }
    private func commitAction(_ d: Device, cue: InterfaceSounds.Cue) {
        guard let old = devices.first(where: { $0.id == d.id }) else { return }
        if old.address != d.address || old.routeKey != d.routeKey { stop() }
        if demo {
            example?.replace(d)
            reindex()
        } else {
            do { try save(d) } catch {
                notice = Notice(error.localizedDescription)
                return
            }
        }
        InterfaceSounds.shared.play(cue)
    }

    private func write(_ proposed: SavedData) throws {
        var next = proposed
        next.reconcile()
        guard !loadFailed else { throw Notice(L("读取异常，已保护原文件。")) }
        try next.validate()
        if let file {
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
        }
        disk = next
        reindex()
        if let group, !groups.contains(group) { self.group = nil }
    }
    func save(_ item: Device) throws {
        guard !demo else { throw Notice(L("演示设备仅供预览。")) }
        var d = item
        d.standardize()
        if let issue = d.issue { throw Notice(issue) }
        guard !devices.contains(where: { $0.id != d.id && $0.identity == d.identity }) else {
            throw Notice(L("已有相同地址和主入口的设备。"))
        }
        var next = disk
        if !devices.contains(where: { $0.id == d.id }) && devices.count >= Archive.limit {
            throw Notice(L("设备数量已达 120 台。"))
        }
        if !checking.isEmpty || reading != nil { stop() }
        next.replace(d)
        try write(next)
    }
    func remove(_ item: Device) throws {
        guard !demo else { return }
        var next = disk
        next.devices.removeAll { $0.id == item.id }
        next.visits?.removeAll { $0.device == item.id }
        next.briefs?.removeAll { $0.device == item.id }
        next.samples.removeAll { $0.device == item.id }
        if checking.contains(item.id) || reading?.device.id == item.id { stop() }
        try write(next)
    }
    func toggleFavorite(_ item: Device) {
        if demo {
            message(L("演示模式不会修改设备"))
            return
        }
        var copy = item
        copy.favorite.toggle()
        do {
            try save(copy)
            message(copy.favorite ? L("已加入常用") : L("已移出常用"))
        } catch { notice = Notice(error.localizedDescription) }
    }
    func eraseHistory() {
        guard !demo else { return }
        stop()
        do {
            var next = disk
            next.samples = []
            next.visits = nil
            next.briefs = nil
            try write(next)
            message(L("已清空检测记录"))
        } catch { notice = Notice(L("清空失败，原记录已保留。")) }
    }
    func importFile(_ url: URL) {
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let bytes = try handle.read(upToCount: Archive.byteLimit + 1) ?? Data()
            panel = .review(try Archive.read(bytes))
        } catch { notice = Notice(error.localizedDescription) }
    }
    func merge(_ items: [Device], reviewingUpdates: Bool = false) throws {
        guard !demo else { return }
        let archive = Archive(devices: items)
        let changes = reviewingUpdates ? archive.changes(to: devices) : archive.additions(to: devices)
        guard !changes.isEmpty else { throw Notice(L("没有可导入的变更。")) }
        stop()
        var next = disk
        var updates = 0
        for var d in changes {
            if let old = devices.first(where: { $0.identity == d.identity }) {
                guard reviewingUpdates && old.id == d.id else { throw Notice(L("请重新核对更改。")) }
                updates += 1
            } else {
                guard !next.devices.contains(where: { $0.id == d.id }) else { throw Notice(L("设备标识重复。")) }
                if let site = next.localSite { d = d.at(site) }
            }
            next.replace(d)
        }
        guard next.devices.count <= Archive.limit else { throw Notice(L("合并后超过 120 台，请减少勾选数量。")) }
        next.selectedGroup = nil
        try write(next)
        changeGroup(nil)
        tab = .home
        message(
            updates == 0
                ? L("已添加 {0} 台设备", changes.count) : L("新增 {0} 台，更新 {1} 台", changes.count - updates, updates))
    }
    func export() {
        guard !demo, !devices.isEmpty else { return }
        do {
            exported = try DeviceFile(Archive(devices: devices))
            exporting = true
        } catch { notice = Notice(error.localizedDescription) }
    }
    func message(_ text: String) {
        toastTask?.cancel()
        toast = text
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { toast = nil }
        }
    }
    func copy(_ value: String) {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: value]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        message(L("已复制，2 分钟后失效"))
    }
    func open(_ item: Device, _ service: Service? = nil) {
        let selected = service ?? item.primary
        guard !locked, devices.contains(item), item.services.contains(selected) else { return }
        if let why = scope.blocked(item) {
            notice = Notice(why)
            return
        }
        let entry = Entry(device: item, service: selected)
        if demo {
            panel = .handoff(entry)
            return
        }
        guard let link = item.resolved(selected).link(item.address) else {
            notice = Notice(L("入口地址无效，请编辑后重试。"))
            return
        }
        if selected.kind == .http {
            panel = .confirmHTTP(entry, link)
            return
        }
        handoff(entry, link: link)
    }
    func handoff(_ entry: Entry, link: URL) {
        let d = entry.device
        guard !demo, !locked, scope.blocked(d) == nil, devices.contains(d),
            d.services.contains(entry.service), d.resolved(entry.service).link(d.address) == link
        else { return }
        UIApplication.shared.open(link) { success in
            guard !self.demo, self.devices.contains(d) else { return }
            if success {
                var next = self.disk
                next.recordOpen(entry)
                do { try self.write(next) } catch { self.notice = Notice(L("入口已交给系统，未能保存最近记录。")) }
            } else if !self.locked {
                self.panel = .fallback(d.resolved(entry.service), d.address)
            }
        }
    }

    func stop() {
        briefTask?.cancel()
        briefTask = nil
        reading = nil
        let savePartial = !checking.isEmpty
        batchID = UUID()
        batch?.cancel()
        batch = nil
        checking.removeAll()
        if savePartial {
            lastAutomatic = Date()
            do { try write(disk) } catch { notice = Notice(L("未能保存部分检测记录。")) }
        }
    }
    @ObservationIgnored private var backgroundDate: Date?

    func leaveForeground(at date: Date = Date()) {
        backgroundDate = date
        stop()
    }
    func returnToForeground(at date: Date = Date()) {
        guard let previous = backgroundDate else { return }
        backgroundDate = nil
        let elapsed = date.timeIntervalSince(previous)
        guard elapsed >= 180 || elapsed < 0 else { return }
        guard disk.resumeAway() else { return }
        if !demo {
            switch panel {
            case .confirmHTTP, .fallback, .confirmTask: panel = nil
            default: break
            }
            reindex()
            lastAutomatic = date
            message(L("已回到外出模式 · 仅用 Tailscale"))
        }
    }
    func tick() {
        now = Date()
        if interval >= 30, active, !locked, !demo, panel == nil, !importing, !exporting,
            checking.isEmpty, !current.isEmpty, now.timeIntervalSince(lastAutomatic) >= Double(interval)
        {
            refresh(current, primaryOnly: true)
        }
    }
    func refresh(_ items: [Device], only: Service? = nil, primaryOnly: Bool = false) {
        guard active, !locked, checking.isEmpty, !items.isEmpty else { return }
        if demo {
            message(L("演示数据 · 不访问网络"))
            return
        }
        let selected = items.filter { devices.contains($0) && scope.blocked($0) == nil }
        if selected.count != items.count {
            message(L("已跳过 {0} 台未配置当前路径的设备", items.count - selected.count))
        }
        let targets = entries(selected).filter { e in
            if let only { return e.service == only && selected.count == 1 }
            return !primaryOnly || e.service.id == e.device.primary.id
        }
        guard !targets.isEmpty else {
            lastAutomatic = Date()
            return
        }
        lastAutomatic = Date()
        checking = Set(selected.map(\.id))
        let token = UUID()
        batchID = token
        batch = Task {
            var remaining = Dictionary(grouping: targets, by: { $0.device.id }).mapValues(\.count)
            await withTaskGroup(of: (UUID, Sample?).self) { jobs in
                var pending = targets.makeIterator()
                func enqueue(_ e: Entry) {
                    jobs.addTask { (e.device.id, await ConnectionCheck().perform(e.device, service: e.service)) }
                }
                for _ in 0..<min(targets.count, 5) {
                    if let e = pending.next() { enqueue(e) }
                }
                for await (id, sample) in jobs {
                    guard !Task.isCancelled, self.batchID == token else {
                        jobs.cancelAll()
                        break
                    }
                    if let sample {
                        now = Date()
                        disk.record(sample)
                        byDevice[id] = disk.samples.filter { $0.device == id }
                    }
                    remaining[id, default: 1] -= 1
                    if remaining[id] == 0 { checking.remove(id) }
                    if let next = pending.next() { enqueue(next) }
                }
            }
            guard self.batchID == token else { return }
            checking.removeAll()
            do { try write(disk) } catch { notice = Notice(L("本次检测记录仅在内存中可用，未能写入本机。")) }
            lastAutomatic = Date()
            batch = nil
        }
    }
    func authenticate(changeTo desired: Bool? = nil) {
        guard !authenticating else { return }
        authenticating = true
        Task {
            defer { authenticating = false }
            do {
                let ok = try await LAContext().evaluatePolicy(
                    .deviceOwnerAuthentication, localizedReason: L("访问网屿的设备与连接记录"))
                if ok {
                    if let desired { UserDefaults.standard.set(desired, forKey: "privateLock") }
                    locked = false
                }
            } catch {
                if desired != nil { notice = Notice(L("未能验证身份，锁定设置保持不变。")) }
            }
        }
    }
}
