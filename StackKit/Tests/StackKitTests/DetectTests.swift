import Foundation
import Testing
@testable import StackKit

struct DetectTests {
    func summary(_ result: DetectResult) -> [String] {
        guard case .found(let drafts) = result else { return ["\(result)"] }
        return drafts.map { "\($0.instance.kind.rawValue) \($0.instance.name) \($0.instance.baseURL.absoluteString)" }
    }

    @Test func dockerEngine() async {
        let t = FakeTransport()
        t.on("/containers/json", fixture: "docker-containers.json")
        let result = await Engine(transport: t).detect(.docker, at: URL(string: "http://nas.local:2375")!, secret: "")
        #expect(summary(result) == ["radarr radarr http://nas.local:17878", "sonarr sonarr-anime http://nas.local:8990", "plex plex http://nas.local:32400"])
    }

    @Test func portainer() async {
        let t = FakeTransport()
        t.on("/api/endpoints", json: #"[{"Id":3}]"#)
        t.on("/api/endpoints/3/docker/containers/json", fixture: "docker-containers.json")
        let result = await Engine(transport: t).detect(.portainer, at: URL(string: "https://nas.local:9443")!, secret: "ptr")
        #expect(summary(result).count == 3)
        #expect(t.requests.allSatisfy { $0.value(forHTTPHeaderField: "X-API-Key") == "ptr" })
    }

    @Test func komodo() async {
        let t = FakeTransport()
        t.on("ListAllDockerContainers", fixture: "komodo-containers.json")
        let result = await Engine(transport: t).detect(.komodo, at: URL(string: "http://100.64.0.5:9120")!, secret: "k\ns")
        #expect(summary(result) == ["glances glances http://100.64.0.5:61208", "radarr radarr http://100.64.0.5:7878"])
    }

    @Test func failureIsReported() async {
        let t = FakeTransport()
        t.on("/api/endpoints", status: 401, json: "")
        let result = await Engine(transport: t).detect(.portainer, at: URL(string: "http://nas.local:9000")!, secret: "bad")
        #expect(result == .failure("Authentication failed (HTTP 401). Check the API key."))
    }
}
