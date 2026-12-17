import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import StackKit

func fixture(_ name: String) -> Data {
    try! Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("Fixtures/\(name)"))
}

/// Recorded responses keyed by URL path (and optionally a substring of the query or body).
final class FakeTransport: Transport, @unchecked Sendable {
    struct Route { var match: String; var status: Int; var body: Data }
    private let lock = NSLock()
    private var routes: [Route] = []
    private var error: URLError?
    private(set) var requests: [URLRequest] = []
    var certificate: (fingerprint: String, systemTrusted: Bool)?

    func on(_ match: String, status: Int = 200, fixture name: String) { on(match, status: status, body: fixture(name)) }
    func on(_ match: String, status: Int = 200, json: String) { on(match, status: status, body: Data(json.utf8)) }
    func on(_ match: String, status: Int, body: Data) {
        lock.withLock { error = nil; routes.insert(Route(match: match, status: status, body: body), at: 0) }
    }
    func fail(_ code: URLError.Code) { lock.withLock { error = URLError(code) } }
    func recover() { lock.withLock { error = nil } }

    func send(_ request: URLRequest, pin: String?) async throws -> (Data, Int) {
        if let certificate {
            try CertificatePolicy.check(fingerprint: certificate.fingerprint, systemTrusted: certificate.systemTrusted, pin: pin)
        }
        return try lock.withLock {
            requests.append(request)
            if let error { throw error }
            let haystack = request.url!.absoluteString + " " + String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            guard let route = routes.first(where: { haystack.contains($0.match) }) else { return (Data(), 404) }
            return (route.body, route.status)
        }
    }
}

func radarr(_ name: String = "Radarr", url: String = "http://nas.local:7878") -> Instance {
    Instance(name: name, kind: .radarr, baseURL: URL(string: url)!)
}

func radarrTransport() -> FakeTransport {
    let t = FakeTransport()
    t.on("/api/v3/system/status", fixture: "radarr-status.json")
    t.on("/api/v3/queue", fixture: "radarr-queue.json")
    t.on("/api/v3/calendar", json: "[]")
    t.on("/api/v3/wanted/missing", json: #"{"records":[]}"#)
    t.on("/api/v3/health", json: "[]")
    return t
}
