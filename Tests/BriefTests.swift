import Foundation
import XCTest

@testable import NetIsle

private final class LocalFixtureProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let u = request.url!
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertEqual(u.host, "station.isle-demo.ts.net")
        XCTAssertEqual(u.port, 9443)
        guard
            let response = HTTPURLResponse(
                url: u, statusCode: u.path == "/moved" ? 301 : 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": u.path == "/auth" ? "text/html" : "application/json"])
        else { return }
        let document = #"{"title":"备份","state":"running","percent":61,"updatedAt":"2026-08-05T06:00:00Z"}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(
            self, didLoad: u.path == "/large" ? Data(repeating: 65, count: 17000) : Data(document.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
final class BriefTests: XCTestCase {
    private func sample(_ path: String) -> Entry {
        var s = Service(.https, 5001, title: "DSM")
        s.taskPath = path
        s.tailPort = 9443
        let d = Device(
            name: "NAS", hardware: .nas, group: "工作室", host: "nas.local", vpn: "station.isle-demo.ts.net",
            useVPN: true, services: [s])
        return Entry(device: d, service: s)
    }
    func testOnlySameHostHTTPS() throws {
        let e = sample("/status.json")
        XCTAssertEqual(e.taskURL?.absoluteString, "https://station.isle-demo.ts.net:9443/status.json")
        XCTAssertNil(e.device.issue)
        for bad in ["//elsewhere", "/../auth", "/?secret", "https://other.invalid/", "/value#h"] {
            XCTAssertNil(sample(bad).taskURL)
            XCTAssertNotNil(sample(bad).device.issue)
        }
        var d = e.device
        d.services[0].kind = .http
        XCTAssertNotNil(d.issue)
        XCTAssertNil(Entry(device: d, service: d.primary).taskURL)
        let copy = try Archive.read(Archive(devices: [e.device]).encoded())
        XCTAssertEqual(copy.devices[0].primary.taskPath, "/status.json")
    }
    func testIsolatedReaderAndLimits() async throws {
        let reader = ReadOnlyDocument()
        let result = try await reader.fetch(sample("/status.json"), testingProtocols: [LocalFixtureProtocol.self])
        XCTAssertEqual(result.percent, 61)
        XCTAssertTrue(result.fresh(result.updatedAt.addingTimeInterval(179)))
        XCTAssertFalse(result.fresh(result.updatedAt.addingTimeInterval(180)))
        for invalid in ["/auth", "/large", "/moved"] {
            do {
                _ = try await reader.fetch(sample(invalid), testingProtocols: [LocalFixtureProtocol.self])
                XCTFail("Rejected format was accepted")
            } catch {}
        }
    }
    func testRejectBadTasks() throws {
        for invalid in [
            #"{"title":"job","state":"running","percent":101,"updatedAt":"2024-12-20T10:10:00Z"}"#,
            #"{"title":"job","state":"done","updatedAt":"2099-12-20T10:10:00Z"}"#,
            #"{"title":"job","state":"????","updatedAt":"2024-12-20T10:10:00Z"}"#,
            #"{"title":"","state":"running","updatedAt":"2024-12-20T10:10:00Z"}"#,
        ] {
            XCTAssertThrowsError(try TaskBrief.parse(Data(invalid.utf8)))
        }
    }
    func testStaleTaskNeverMovesAcrossRoute() {
        var d = SavedData.example
        let saved = d.devices[0]
        let old = Entry(device: saved, service: saved.primary)
        XCTAssertEqual(d.briefs?.filter { $0.matches(old) }.count, 1)
        d.setSite(saved.group)
        let local = d.devices[0]
        let current = Entry(device: local, service: local.primary)
        XCTAssertEqual(d.briefs?.filter { $0.matches(current) }.count, 0)
        var changed = local
        changed.services[0].taskPath = "/new"
        d.replace(changed)
        XCTAssertEqual(d.briefs?.filter { $0.matches(old) }.count, 0)
    }
}
