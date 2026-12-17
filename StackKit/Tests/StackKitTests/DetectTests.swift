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
        t.on("ListServers", json: #"[{"id":"srv1","info":{"address":"https://periphery:8120"}}]"#)
        t.on("ListAllDockerContainers", fixture: "komodo-containers.json")
        let result = await Engine(transport: t).detect(.komodo, at: URL(string: "http://100.64.0.5:9120")!, secret: "k\ns")
        #expect(summary(result) == ["glances glances http://100.64.0.5:61208", "radarr radarr http://100.64.0.5:7878"])
    }

    /// Bug 3: a container on another server must not be given the manager's address.
    @Test func komodoContainerOnAnotherServerIsNotPutOnTheCoreHost() async {
        let t = FakeTransport()
        t.on("ListServers", json: #"[{"id":"srv1","name":"core","info":{"address":"https://100.64.0.5:8120"}},{"id":"srv2","name":"media","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: #"[{"server_id":"srv1","name":"radarr","image":"lscr.io/linuxserver/radarr:latest","ports":[]},{"server_id":"srv2","name":"sonarr","image":"lscr.io/linuxserver/sonarr:latest","ports":[]}]"#)
        let found = summary(await Engine(transport: t).detect(.komodo, at: URL(string: "http://100.64.0.5:9120")!, secret: "k\ns"))
        #expect(found.contains("radarr radarr http://100.64.0.5:7878"))
        #expect(found.contains("sonarr sonarr http://10.0.0.6:8989"))
    }

    @Test func portainerContainerInAnotherEnvironmentIsNotPutOnTheManagerHost() async {
        let t = FakeTransport()
        t.on("/api/endpoints", json: #"[{"Id":1,"Type":1,"URL":"unix:///var/run/docker.sock"},{"Id":2,"Type":2,"URL":"tcp://10.0.0.6:9001","PublicURL":"10.0.0.6"}]"#)
        t.on("/api/endpoints/1/docker/containers/json", json: #"[{"Image":"lscr.io/linuxserver/radarr","Names":["/radarr"],"Ports":[]}]"#)
        t.on("/api/endpoints/2/docker/containers/json", json: #"[{"Image":"lscr.io/linuxserver/sonarr","Names":["/sonarr"],"Ports":[]}]"#)
        let found = summary(await Engine(transport: t).detect(.portainer, at: URL(string: "https://nas.local:9443")!, secret: "ptr"))
        #expect(found.contains("radarr radarr http://nas.local:7878"))
        #expect(found.contains("sonarr sonarr http://10.0.0.6:8989"))
    }

    @Test func containerWhoseServerHasNoAddressIsSkipped() async {
        let t = FakeTransport()
        t.on("ListServers", json: #"[{"id":"srv2","info":{"address":""}}]"#)
        t.on("ListAllDockerContainers", json: #"[{"server_id":"srv2","name":"sonarr","image":"lscr.io/linuxserver/sonarr"}]"#)
        #expect(await Engine(transport: t).detect(.komodo, at: URL(string: "http://nas.local:9120")!, secret: "k\ns") == .found([]))
    }

    @Test func failureIsReported() async {
        let t = FakeTransport()
        t.on("/api/endpoints", status: 401, json: "")
        let result = await Engine(transport: t).detect(.portainer, at: URL(string: "http://nas.local:9000")!, secret: "bad")
        #expect(result == .failure("Authentication failed (HTTP 401). Check the API key."))
    }
}
