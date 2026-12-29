import Foundation

// No URL, command or login information can be supplied by a status document.
struct TaskBrief: Codable, Equatable {
    enum State: String, Codable {
        case running, done, failed, paused
        var label: String {
            switch self {
            case .running: L("进行中")
            case .done: L("已完成")
            case .failed: L("失败")
            case .paused: L("已暂停")
            }
        }
    }
    var title: String
    var state: State
    var percent: Int?
    var updatedAt: Date

    func fresh(_ now: Date) -> Bool { (0..<180).contains(now.timeIntervalSince(updatedAt)) }
    static func parse(_ data: Data, now: Date = Date()) throws -> TaskBrief {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard data.count <= 16384, let t = try? decoder.decode(Self.self, from: data),
            (1...48).contains(t.title.clean.count), t.title.safeText, t.title.count <= 48,
            t.updatedAt.timeIntervalSince1970 > 0, t.updatedAt <= now.addingTimeInterval(5),
            t.percent == nil || (0...100).contains(t.percent!)
        else { throw Notice(L("任务摘要字段或采样时间无效。")) }
        return t
    }
}

struct BriefRecord: Codable, Identifiable {
    let device: UUID
    let service: UUID
    let route: String
    let target: String
    var brief: TaskBrief
    var id: String { device.uuidString + service.uuidString + route + target }
    init(_ entry: Entry, _ summary: TaskBrief) {
        device = entry.device.id
        service = entry.service.id
        route = entry.device.routeKey
        target = entry.target
        brief = summary
    }
    func matches(_ e: Entry) -> Bool {
        device == e.device.id && service == e.service.id && route == e.device.routeKey && target == e.target
    }
}

extension Entry {
    var taskURL: URL? {
        guard service.kind == .https, let path = service.taskPath, !path.isEmpty,
            Service.validPath(path, for: .https)
        else { return nil }
        var query = device.resolved(service)
        query.path = path
        return query.link(device.address)
    }
}

final class ReadOnlyDocument: NSObject, URLSessionTaskDelegate {
    // Reject redirects. Use the system trust evaluation and no authentication storage.
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
    func urlSession(
        _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
            completionHandler(.performDefaultHandling, nil)
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
    func fetch(_ e: Entry, testingProtocols: [AnyClass]? = nil) async throws -> TaskBrief {
        guard let url = e.taskURL else { throw Notice(L("请先在 HTTPS 入口设置任务路径。")) }
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 6
        c.timeoutIntervalForResource = 8
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.urlCredentialStorage = nil
        c.urlCache = nil
        if let testingProtocols { c.protocolClasses = testingProtocols }
        let reader = URLSession(configuration: c, delegate: self, delegateQueue: nil)
        defer { reader.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await reader.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.mimeType == "application/json",
            http.url == url, http.expectedContentLength <= 16384
        else { throw Notice(L("来源需直接返回有效的 JSON，最多 16 KB。")) }
        var payload = Data()
        for try await byte in bytes {
            guard payload.count < 16384 else { throw Notice(L("摘要超过 16 KB。")) }
            payload.append(byte)
        }
        return try TaskBrief.parse(payload)
    }
}
