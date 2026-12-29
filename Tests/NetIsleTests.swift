import Network
import SwiftUI
import XCTest

@testable import NetIsle

final class NetIsleTests: XCTestCase {
    func device(_ name: String = "NAS", host: String = "nas.local", port: Int = 5001) -> Device {
        Device(name: name, hardware: .nas, group: "港湾", host: host, services: [Service(.https, port)])
    }
    func testAcceptedHosts() {
        for value in [
            "127.0.0.1", "192.168.1.4", "100.96.1.22", "machine.local", "host-1", "::1", "fd01:2:3::aa",
            "test.example.net",
        ] {
            XCTAssertTrue(Host.valid(value), value)
        }
        XCTAssertEqual(Host.normalize("  NAS.local. "), "nas.local")
        XCTAssertEqual(Host.normalize("[FD00::1]"), "fd00::1")
    }
    func testRejectedHosts() {
        for value in [
            "", "127.1.2.999", "192.168.01.1", "127.1", "127.0x100", "33.44", "-v", "-oProxyCommand=foo",
            "http://bad", "0.0.0.0", "::", "a b", "user@nas", "nas.\n", "nas:2222", "224.0.0.5", "255.255.255.255",
            "a..b", "*.test", "fe80::1%en0", "192.0.2.0/24", "0:0:0:0:0:0:0:0", "0:0:0:0:0:ffff:7f00:1",
        ] {
            XCTAssertFalse(Host.valid(value), value)
        }
    }
    func testWebImportAndPaths() throws {
        let (h, s) = try XCTUnwrap(Host.parseLink("https://NAS.local:5001/web"))
        XCTAssertEqual(h, "nas.local")
        XCTAssertEqual(s.port, 5001)
        XCTAssertEqual(s.path, "/web")
        XCTAssertEqual(s.link(h)?.absoluteString, "https://nas.local:5001/web")
        XCTAssertEqual(Service(.https).link("fd00::11")?.absoluteString, "https://[fd00::11]")
        for value in [
            "https://user:pw@nas.local", "https://user@nas.local", "https://nas.local/api?k=v",
            "https://nas.local/#hash", "https://nas.local:99999", "ssh://nas.local/foo", "javascript:abc",
            "file:///app", "https://nas.local/%2Fbad", "https://nas.local/%2E%2E/pass",
            "https://nas.local/../admin",
        ] {
            XCTAssertNil(Host.parseLink(value), value)
        }
    }
    func testClientLinks() {
        XCTAssertEqual(Service(.ssh, 22022).copyTarget("gw.local"), "ssh -p 22022 gw.local")
        XCTAssertEqual(Service(.ssh).copyTarget("gw.local"), "ssh gw.local")
        XCTAssertEqual(Service(.vnc).link("desk.local")?.absoluteString, "vnc://desk.local")
        XCTAssertEqual(Service(.rdp).copyTarget("desk.local"), "desk.local:3389")
        XCTAssertEqual(
            Service(.rdp).link("desk.local")?.absoluteString.removingPercentEncoding,
            "rdp://full address=s:desk.local:3389")
        XCTAssertEqual(Service(.smb, path: "/Public").copyTarget("nas.local"), "smb://nas.local/Public")
        for kind in Transport.allCases { XCTAssertNotNil(Service(kind).link("fd00::1")) }
    }
    func testBadPortsAndDuplicates() {
        for p in [-10, 0, 65536, Int.max] { XCTAssertNotNil(device(port: p).issue) }
        var d = device()
        d.services.append(Service(.https, 5001))
        XCTAssertNotNil(d.issue)
        d.services = []
        XCTAssertNotNil(d.issue)
        d.services = [Service(.https)]
        d.vpn = d.host
        XCTAssertNotNil(d.issue)
        d.vpn = "nas.test"
        d.name = "bad\u{202E}name"
        XCTAssertNotNil(d.issue)
    }
    func testJSONRoundtripAndDuplicateHandling() throws {
        let devices = SavedData.example.devices
        let archive = try Archive.read(Archive(devices: devices).encoded())
        XCTAssertEqual(archive.devices.map(\.identity), devices.map(\.identity))
        XCTAssertNotEqual(devices[0].id, archive.devices[0].id)
        XCTAssertEqual(archive.additions(to: devices).count, 0)
        let d = device()
        XCTAssertEqual(Archive(devices: [d, d, d]).additions(to: []).count, 1)
        XCTAssertFalse(String(decoding: try archive.encoded(), as: UTF8.self).contains("samples"))
    }
    func testArchiveValidation() throws {
        XCTAssertThrowsError(try Archive.read(Data(repeating: 1, count: 1_048_577)))
        XCTAssertThrowsError(try Archive.read(Data("notJSON".utf8)))
        XCTAssertThrowsError(try Archive.read(Archive(devices: []).encoded()))
        XCTAssertThrowsError(try Archive.read(Archive(devices: [device(host: "")]).encoded()))
        XCTAssertThrowsError(try Archive.read(Archive(devices: Array(repeating: device(), count: 121)).encoded()))
        XCTAssertThrowsError(try Archive.read(Archive(version: 3, devices: [device()]).encoded()))
    }
    func testNetworkChoiceAndStaleness() {
        var d = device()
        d.vpn = "alternate.local"
        XCTAssertEqual(d.target, "nas.local:5001")
        d.useVPN = true
        XCTAssertEqual(d.target, "alternate.local:5001")
        let s = Sample(device: d.id, target: d.target, outcome: .timeout)
        XCTAssertTrue(s.fresh(at: s.date.addingTimeInterval(179)))
        XCTAssertFalse(s.fresh(at: s.date.addingTimeInterval(180)))
        XCTAssertFalse(s.fresh(at: s.date.addingTimeInterval(-10)))
    }
    func testHistoryIsolationAndLimit() {
        let a = device()
        let b = device("Office", host: "office.local")
        var data = SavedData(devices: [a, b])
        for n in 0..<85 { data.record(Sample(device: a.id, target: a.target, outcome: .reachable, ms: n)) }
        data.record(Sample(device: b.id, target: a.target, outcome: .failed))
        XCTAssertEqual(data.samples.count, 48)
        data.record(Sample(device: b.id, target: b.target, outcome: .failed))
        XCTAssertEqual(data.samples.count, 49)
        XCTAssertEqual(data.samples[1].ms, 84)
    }
    @MainActor func testPersistenceAndDemoSeparation() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let l = Library(url: url)
        var d = device()
        try l.save(d)
        XCTAssertThrowsError(try l.save(device("Duplicate")))
        let bytes = try Data(contentsOf: url)
        l.toggleDemo()
        XCTAssertTrue(l.demo)
        XCTAssertEqual(l.devices.count, 8)
        XCTAssertThrowsError(try l.save(d))
        l.refresh(l.devices)
        XCTAssertTrue(l.checking.isEmpty)
        l.toggleDemo()
        XCTAssertEqual(l.devices, [d])
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        d.name = "Renamed"
        try l.save(d)
        l.changeGroup("港湾")
        let fresh = Library(url: url)
        XCTAssertEqual(fresh.group, "港湾")
        fresh.toggleDemo()
        fresh.changeGroup("工作室")
        fresh.toggleDemo()
        XCTAssertEqual(fresh.group, "港湾")
        XCTAssertEqual(fresh.devices, [d])
        try fresh.remove(d)
        XCTAssertTrue(Library(url: url).devices.isEmpty)
    }
    @MainActor func testUnreadableFileIsProtected() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let raw = Data("incomplete".utf8)
        try raw.write(to: url)
        let l = Library(url: url)
        XCTAssertTrue(l.loadFailed)
        XCTAssertThrowsError(try l.save(device()))
        XCTAssertEqual(try Data(contentsOf: url), raw)
    }
    @MainActor func testMergeSubset() async throws {
        let l = Library(inMemory: true)
        try l.save(device())
        let additions = [device(), device("Host", host: "pve.local")]
        try l.merge(additions)
        XCTAssertEqual(l.devices.count, 2)
        XCTAssertThrowsError(try l.merge(additions))
        XCTAssertEqual(l.samples.count, 0)
    }
    @MainActor func testActualLoopbackHandshakeAndHistory() async throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: params)
        let ready = expectation(description: "listener ready")
        let accepted = expectation(description: "accepted")
        listener.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        listener.newConnectionHandler = { conn in
            accepted.fulfill()
            conn.cancel()
        }
        listener.start(queue: DispatchQueue(label: "isle.test"))
        defer { listener.cancel() }
        await fulfillment(of: [ready], timeout: 4)
        let port = try XCTUnwrap(listener.port)
        var d = device(host: "127.0.0.1", port: Int(port.rawValue))
        let l = Library(inMemory: true)
        try l.save(d)
        l.refresh([d])
        await fulfillment(of: [accepted], timeout: 5)
        for _ in 0..<100 where !l.checking.isEmpty { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertEqual(l.status(d)?.outcome, .reachable)
        XCTAssertGreaterThanOrEqual(l.status(d)?.ms ?? 0, 1)
        d.host = "localhost"
        try l.save(d)
        XCTAssertEqual(l.samples.count, 0)
        listener.cancel()
        try await Task.sleep(for: .milliseconds(150))
        let result = await ConnectionCheck().perform(
            device(host: "127.0.0.1", port: Int(port.rawValue)), timeout: 2)
        XCTAssertEqual(result?.outcome, .refused)
    }
    func testCancellation() async {
        let local = device(host: "127.0.0.1", port: 64511)
        let op = Task { await ConnectionCheck().perform(local, timeout: 1) }
        op.cancel()
        let sample = await op.value
        XCTAssertNil(sample)
    }

    func testDiagramPagesDoNotDropDevices() {
        for count in [1, 2, 3, 4, 5, 6, 9, 10, 120] {
            var list = (1...count).map { device("NAS \($0)", host: "nas-\($0).local") }
            list[0].hardware = .router
            if count > 5 { list[count - 1].group = "工作室" }
            let pages = Device.diagrams(list)
            XCTAssertTrue(pages.allSatisfy { (1...5).contains($0.count) })
            XCTAssertEqual(Set(pages.flatMap { $0 }.map(\.id)), Set(list.map(\.id)))
        }
    }
    @MainActor func testFilterResetsAndGroupSelection() async throws {
        let library = Library(inMemory: true)
        library.toggleDemo()
        library.deviceType = .router
        library.deviceSearch = "test"
        library.showDevices("异常")
        XCTAssertEqual(library.deviceFilter, "异常")
        XCTAssertNil(library.deviceType)
        XCTAssertTrue(library.deviceSearch.isEmpty)
        library.changeGroup(L("工作室"))
        XCTAssertEqual(library.current.map(\.name), ["Pixel Tower", "DriftBook"])
        XCTAssertEqual(library.deviceFilter, "全部")
        library.toggleDemo()
        XCTAssertNil(library.group)
        XCTAssertTrue(library.devices.isEmpty)
    }
    @MainActor func testFileImportRequiresReview() async throws {
        let l = Library(inMemory: true)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Archive(devices: SavedData.example.devices).encoded().write(to: file)
        l.importFile(file)
        guard case .review(let a) = l.panel else {
            XCTFail("no review")
            return
        }
        XCTAssertEqual(l.devices.count, 0)
        XCTAssertTrue(l.checking.isEmpty)
        try l.merge(Array(a.devices.prefix(2)))
        XCTAssertEqual(l.devices.count, 2)
        XCTAssertTrue(l.checking.isEmpty)
    }
    @MainActor func testSyntheticBonjourCandidate() async throws {
        // Validate our browser's service mapping and delegate behavior using an unpublished entry.
        let browser = Advertisements()
        let net = NetServiceBrowser()
        let service = NetService(domain: "local.", type: "_smb._tcp.", name: "File Test", port: 445)
        browser.netServiceBrowser(net, didFind: service, moreComing: false)
        browser.netServiceBrowser(net, didFind: service, moreComing: false)
        XCTAssertEqual(browser.items.count, 1)
        XCTAssertEqual(Advertisements.kinds[service.type], .smb)
        browser.netServiceBrowser(net, didRemove: service, moreComing: false)
        XCTAssertTrue(browser.items.isEmpty)
        let declared = Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String] ?? []
        XCTAssertEqual(Set(declared.map { $0 + "." }), Set(Advertisements.kinds.keys))
    }
    @MainActor func testRefreshCancelledBeforeDeviceRemoval() async throws {
        let l = Library(inMemory: true)
        let d = device(host: "127.0.0.1", port: 61951)
        try l.save(d)
        l.refresh([d])
        try l.remove(d)
        try await Task.sleep(for: .milliseconds(70))
        XCTAssertTrue(l.checking.isEmpty)
        XCTAssertTrue(l.samples.isEmpty)
    }
}

// Render actual SwiftUI views in a controlled content area. This is a layout check, not a device substitute.
final class LayoutTests: XCTestCase {
    @MainActor func testOverviewWidths() async throws {
        let library = Library(inMemory: true)
        library.toggleDemo()
        let previous = library.language
        defer { library.chooseLanguage(previous) }
        library.chooseLanguage(.english)
        try await snapshot(
            NavigationStack { Home() }, library: library, width: 375, height: 590, name: "en-compact")
        try await snapshot(
            NavigationStack { Home() }.dynamicTypeSize(.accessibility1), library: library, width: 375, height: 690,
            name: "en-larger-text")
        library.chooseLanguage(.chinese)
        try await snapshot(
            NavigationStack { Home() }, library: library, width: 375, height: 590, name: "13-compact")
        try await snapshot(NavigationStack { Home() }, library: library, width: 440, height: 826, name: "14-wide")
        try await snapshot(
            NavigationStack { Home() }.dynamicTypeSize(.accessibility1), library: library, width: 375, height: 690,
            name: "15-larger-text")
        let d = Device(name: "", hardware: .nas, group: "港湾", host: "", services: [Hardware.nas.initial])
        try await snapshot(
            NavigationStack { Editor(device: d, creating: true) }, library: library, width: 402, height: 808,
            name: "09-form")
    }
    @MainActor private func snapshot<Screen: View>(
        _ view: Screen, library: Library, width: CGFloat, height: CGFloat, name: String
    ) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let parent = UIViewController()
        window.rootViewController = parent
        window.windowLevel = .normal + 1
        window.isHidden = false
        defer { window.isHidden = true }
        let frame = CGRect(x: 0, y: 0, width: width, height: height)
        let host = UIHostingController(
            rootView: view.environment(library).environment(\.locale, Locale(identifier: "zh_Hans_CN")).frame(
                width: width, height: height
            ).tint(.sea))
        host.overrideUserInterfaceStyle = .dark
        host.view.backgroundColor = .black
        host.safeAreaRegions = []
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.view.frame = frame
        host.didMove(toParent: parent)
        defer {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(540))
        let image = UIGraphicsImageRenderer(size: frame.size).image { _ in
            host.view.drawHierarchy(in: frame, afterScreenUpdates: true)
        }
        XCTAssertEqual(image.size, frame.size)
        let attachment = XCTAttachment(image: image, quality: .original)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
