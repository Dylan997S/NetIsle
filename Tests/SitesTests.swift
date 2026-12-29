import XCTest

@testable import NetIsle

final class SitesTests: XCTestCase {
    private func pair() -> [Device] {
        ["港湾", "山屋"].enumerated().map { i, g in
            Device(
                name: "NAS", hardware: .nas, group: g, host: "192.0.2.4", vpn: "100.66.\(i).4",
                services: [Service(.ssh), Service(.https, 5001, title: "DSM")])
        }
    }
    @MainActor func testReviewUpdatesAreExplicit() throws {
        let l = Library(inMemory: true)
        try l.merge(pair())
        let original = l.devices[0]
        var d = original
        d.id = UUID()
        d.useVPN = false
        d.services[1].id = UUID()
        let originalService = original.services[1].id
        XCTAssertTrue(Archive(devices: [d]).changes(to: l.devices).isEmpty)
        d.services[1].pinned = true
        let changes = Archive(devices: [d]).changes(to: l.devices)
        XCTAssertEqual(changes.count, 1)
        XCTAssertThrowsError(try l.merge(changes))
        XCTAssertTrue(l.pins.isEmpty)
        try l.merge(changes, reviewingUpdates: true)
        XCTAssertEqual(l.devices.count, 2)
        XCTAssertEqual(l.pins.first?.service.id, originalService)
        XCTAssertTrue(l.devices[0].inTail)
    }
    @MainActor func testLocalChoiceExpiresWhenTravelling() throws {
        let l = Library(inMemory: true)
        try l.merge(pair())
        let time = Date()
        l.switchSite("山屋")
        l.leaveForeground(at: time)
        l.returnToForeground(at: time.addingTimeInterval(179))
        XCTAssertEqual(l.scope.site, "山屋")
        XCTAssertFalse(l.devices[1].inTail)
        l.leaveForeground(at: time)
        l.returnToForeground(at: time.addingTimeInterval(180))
        XCTAssertEqual(l.scope.site, "")
        XCTAssertTrue(l.devices.allSatisfy(\.inTail))
        XCTAssertTrue(l.checking.isEmpty)
        l.switchSite("港湾")
        l.leaveForeground(at: time)
        l.returnToForeground(at: time.addingTimeInterval(-1))
        XCTAssertEqual(l.scope.site, "")
    }
    @MainActor func testLastDeviceRemovalResetsSite() throws {
        let l = Library(inMemory: true)
        try l.merge(pair())
        for item in l.devices { try l.remove(item) }
        XCTAssertNil(l.scope.site)
        var d = pair()[0]
        d.vpn = ""
        try l.save(d)
        XCTAssertNil(l.scope.blocked(d))
        l.switchSite("港湾")
        let start = Date()
        l.leaveForeground(at: start)
        l.returnToForeground(at: start.addingTimeInterval(181))
        XCTAssertEqual(l.scope.site, "港湾")
        XCTAssertNil(l.scope.blocked(l.devices[0]))
    }
    func testTailBoundaries() {
        for h in [
            "100.64.0.1", "100.127.255.254", "node.net.ts.net", "fd7a:115c:a1e0::5",
            "fd7a:115c:a1e0:b1a:0:4:c000:201",
        ] {
            XCTAssertTrue(Host.isTail(h), h)
        }
        for h in ["100.63.1.1", "100.128.0.1", "sub.ts.net.fake", "fd7a:115c:bad::2", "192.0.2.8", "notts.net"] {
            XCTAssertFalse(Host.isTail(h), h)
        }
    }
    func testOverlappingLAN() throws {
        var data = SavedData(devices: pair())
        try data.migrate()
        XCTAssertEqual(data.localSite, "")
        XCTAssertEqual(data.devices.map(\.address), ["100.66.0.4", "100.66.1.4"])
        data.setSite("港湾")
        XCTAssertEqual(data.devices.map(\.address), ["192.0.2.4", "100.66.1.4"])
        let policy = NetworkScope(devices: data.devices, site: data.localSite)
        XCTAssertNil(policy.blocked(data.devices[1]))
        XCTAssertNotNil(policy.blocked(pair()[1]))
        data.setSite("山屋")
        XCTAssertEqual(data.devices.map(\.address), ["100.66.0.4", "192.0.2.4"])
        XCTAssertEqual(Archive(devices: pair()).additions(to: []).count, 2)
    }
    func testOverlappingSubnetAndTailConflicts() throws {
        var devices = pair()
        devices[1].vpn = devices[1].host
        devices[1].vpnRole = .subnet
        XCTAssertNil(devices[1].issue)
        var policy = NetworkScope(devices: devices, site: "")
        XCTAssertNotNil(policy.blocked(devices[1].at("")))
        devices[1].vpnRole = .tailscale
        XCTAssertNotNil(devices[1].issue)
        devices[1].vpn = devices[0].vpn
        policy = NetworkScope(devices: devices, site: "")
        XCTAssertNotNil(policy.blocked(devices[1].at("")))
        devices[1].vpn = "fd7a:115c:a1e0:b1a:0:2:c000:204"
        policy = NetworkScope(devices: devices, site: "")
        XCTAssertNil(policy.blocked(devices[1].at("")))
    }
    @MainActor func testBlockedDoesNotEnterQueue() throws {
        let l = Library(inMemory: true)
        var devices = pair()
        devices[1].vpn = ""
        try l.merge(devices)
        l.switchSite("港湾")
        XCTAssertNotNil(l.scope.blocked(l.devices[1]))
        l.refresh([l.devices[1]])
        XCTAssertTrue(l.checking.isEmpty)
        XCTAssertEqual(l.tally(l.current).held, 2)
        l.open(l.devices[1])
        XCTAssertNotNil(l.notice)
        XCTAssertTrue(l.visits.isEmpty)
        l.switchSite("山屋")
        XCTAssertNil(l.scope.blocked(l.devices[1]))
    }
    @MainActor func testDemoIssueRecoveriesAndPin() {
        let l = Library(inMemory: true)
        l.toggleDemo()
        XCTAssertEqual(l.tally(l.current).total, 18)
        XCTAssertEqual(l.tally(l.current).ok, 17)
        XCTAssertEqual(l.alerts.count, 1)
        let issue = l.alerts[0]
        XCTAssertEqual(issue.service.kind, .ssh)
        XCTAssertEqual(l.alternative(issue)?.label, "DSM")
        XCTAssertEqual(l.tally([issue.device]).title, L("部分异常"))
        XCTAssertEqual(l.episodes.count, 3)
        XCTAssertEqual(l.episodes[0].count, 3)
        XCTAssertEqual(l.episodes.filter { $0.recovery != nil }.count, 2)
        l.pin(issue)
        XCTAssertEqual(l.pins.count, 5)
        l.switchSite(issue.device.group)
        XCTAssertTrue(l.alerts.isEmpty)
        XCTAssertEqual(l.tally(l.current).waiting, 7)
        l.switchSite("")
        XCTAssertEqual(l.alerts.count, 1)
        l.toggleDemo()
        XCTAssertTrue(l.devices.isEmpty)
    }
    func testSeparatePortsAndRoutes() {
        var d = pair()[0]
        d.services[1].tailPort = 443
        var data = SavedData(devices: [d])
        data.record(
            Sample(
                device: d.id, target: d.target(for: d.services[1]), outcome: .refused, service: d.services[1].id,
                route: "lan"))
        data.setSite("")
        let remote = data.devices[0]
        XCTAssertEqual(remote.target(for: d.services[1]), "100.66.0.4:443")
        XCTAssertFalse(remote.matches(data.samples.first!, service: d.services[1]))
        data.record(Sample(device: d.id, target: d.target, outcome: .timeout, service: d.primary.id, route: "lan"))
        XCTAssertEqual(data.samples.count, 1)
        data.record(
            Sample(
                device: d.id, target: remote.target(for: d.services[1]), outcome: .reachable,
                service: d.services[1].id, route: "tailscale"))
        XCTAssertEqual(data.samples.count, 2)
        var edited = remote
        edited.services[1].pinned = true
        data.replace(edited)
        XCTAssertEqual(data.samples.count, 2)
        edited.services[1].path = "/admin"
        data.replace(edited)
        XCTAssertTrue(data.samples.isEmpty)
    }
    @MainActor func testV1MigrationAndExport() throws {
        let devices = pair()
        let d = devices[0]
        let original = SavedData(
            devices: devices, samples: [Sample(device: d.id, target: d.target, outcome: .reachable, ms: 9)])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try JSONEncoder().encode(original).write(to: file)
        let l = Library(url: file)
        XCTAssertFalse(l.loadFailed)
        XCTAssertNil(l.last(l.devices[0]))
        l.switchSite("港湾")
        XCTAssertEqual(l.last(l.devices[0])?.ms, 9)
        l.pin(Entry(device: l.devices[0], service: d.services[1]))
        let copy = Library(url: file)
        XCTAssertEqual(copy.scope.site, "")
        XCTAssertTrue(copy.devices[0].inTail)
        XCTAssertNil(copy.last(copy.devices[0]))
        copy.switchSite("港湾")
        XCTAssertEqual(copy.last(copy.devices[0])?.ms, 9)
        XCTAssertEqual(copy.pins.count, 1)
        let bytes = try Archive(devices: copy.devices).encoded()
        XCTAssertTrue(try Archive.read(bytes).devices[0].services[1].pinned == true)
        XCTAssertEqual(try Archive.read(Archive(version: 1, devices: devices).encoded()).devices.count, 2)
    }
}
