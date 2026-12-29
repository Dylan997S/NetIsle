import Foundation
import Network

// One short TCP handshake per explicitly saved service. No payload, login, or range expansion.
final class ConnectionCheck: @unchecked Sendable {
    private let worker = DispatchQueue(label: "isle.check", qos: .userInitiated)
    private var continuation: CheckedContinuation<Sample?, Never>?
    private var connection: NWConnection?
    private var deadline: DispatchWorkItem?
    private var stopped = false

    func perform(_ device: Device, service: Service? = nil, timeout: Double = 4) async -> Sample? {
        guard !device.services.isEmpty else { return nil }
        let entry = service ?? device.primary
        guard device.services.contains(entry) else { return nil }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { promise in
                worker.async {
                    guard !self.stopped, device.issue == nil,
                        let port = NWEndpoint.Port(rawValue: UInt16(device.resolved(entry).port))
                    else {
                        promise.resume(returning: nil)
                        return
                    }
                    self.continuation = promise
                    let connection = NWConnection(host: NWEndpoint.Host(device.address), port: port, using: .tcp)
                    self.connection = connection
                    let start = DispatchTime.now().uptimeNanoseconds
                    let timer = DispatchWorkItem { [weak self] in
                        self?.finish(
                            Sample(
                                device: device.id, target: device.target(for: entry), outcome: .timeout,
                                service: entry.id, route: device.routeKey))
                    }
                    self.deadline = timer
                    self.worker.asyncAfter(deadline: .now() + timeout, execute: timer)
                    connection.stateUpdateHandler = { [weak self, weak connection] state in
                        guard let self, !self.stopped else { return }
                        let result: Outcome
                        var ms: Int?
                        switch state {
                        case .ready:
                            result = .reachable
                            ms = max(1, Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000))
                        case .failed(let error): result = Self.outcome(error)
                        case .waiting(let error):
                            if connection?.currentPath?.unsatisfiedReason == .localNetworkDenied {
                                result = .denied
                            } else {
                                result = Self.outcome(error)
                                if result == .failed || result == .noRoute { return }
                            }
                        case .cancelled:
                            self.finish(nil)
                            return
                        default: return
                        }
                        self.finish(
                            Sample(
                                device: device.id, target: device.target(for: entry), outcome: result, ms: ms,
                                service: entry.id, route: device.routeKey))
                    }
                    connection.start(queue: self.worker)
                }
            }
        } onCancel: {
            self.worker.async { self.finish(nil) }
        }
    }
    private func finish(_ result: Sample?) {
        guard !stopped else { return }
        stopped = true
        deadline?.cancel()
        deadline = nil
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        continuation?.resume(returning: result)
        continuation = nil
    }
    static func outcome(_ error: NWError) -> Outcome {
        switch error {
        case .dns: .dns
        case .posix(.ECONNREFUSED): .refused
        case .posix(.ETIMEDOUT): .timeout
        case .posix(.EPERM), .posix(.EACCES): .denied
        case .posix(.ENETDOWN), .posix(.ENETUNREACH), .posix(.EHOSTUNREACH): .noRoute
        default: .failed
        }
    }
}

final class Advertisements: NSObject, ObservableObject, NetServiceBrowserDelegate, NetServiceDelegate {
    @Published private(set) var items: [NetService] = []
    @Published var resolving: NetService?
    @Published var error: String?
    var selected: ((Device) -> Void)?
    private var browsers: [NetServiceBrowser] = []
    static let kinds: [String: Transport] = [
        "_http._tcp.": .http, "_https._tcp.": .https, "_ssh._tcp.": .ssh, "_smb._tcp.": .smb, "_rfb._tcp.": .vnc,
    ]

    func start() {
        stop()
        error = nil
        for type in Self.kinds.keys {
            let browser = NetServiceBrowser()
            browser.delegate = self
            browsers.append(browser)
            browser.searchForServices(ofType: type, inDomain: "local.")
        }
    }
    func stop() {
        for browser in browsers {
            browser.delegate = nil
            browser.stop()
        }
        browsers.removeAll()
        resolving?.delegate = nil
        resolving?.stop()
        resolving = nil
        items.removeAll()
    }
    func choose(_ service: NetService) {
        guard resolving == nil else { return }
        error = nil
        resolving = service
        service.delegate = self
        service.resolve(withTimeout: 5)
    }
    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        guard items.count < 200, !items.contains(service) else { return }
        items.append(service)
        items.sort { ($0.name, $0.type) < ($1.name, $1.type) }
    }
    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        items.removeAll { $0 == service }
    }
    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        error = L("未能浏览本地服务，请检查 Wi-Fi 和本地网络权限。")
    }
    func netServiceDidResolveAddress(_ sender: NetService) {
        guard sender == resolving else { return }
        resolving = nil
        guard let host = sender.hostName.map(Host.normalize), host.hasSuffix(".local"), Host.valid(host),
            let kind = Self.kinds[sender.type], (1...65535).contains(sender.port)
        else {
            error = L("该服务没有返回可用的本地域名或端口，请手动添加。")
            return
        }
        let hardware: Hardware = kind == .smb ? .nas : kind == .vnc ? .monitor : kind == .ssh ? .server : .other
        selected?(
            Device(
                name: String(sender.name.prefix(32)), hardware: hardware, group: L("家中"),
                host: host, services: [Service(kind, sender.port)]))
    }
    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        guard sender == resolving else { return }
        resolving = nil
        error = L("未能解析该设备，请重试或手动添加。")
    }
}
