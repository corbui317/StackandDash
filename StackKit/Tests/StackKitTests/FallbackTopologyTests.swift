import Foundation
import Testing
@testable import StackKit

struct FallbackTopologyTests {
    let docker = Instance(name: "Docker host", kind: .docker, baseURL: URL(string: "http://192.168.1.20:2375")!)
    let portainer = Instance(name: "Portainer", kind: .portainer, baseURL: URL(string: "https://192.168.1.20:9443")!)

    @Test func dockerComposeLabelsBecomeStacksAndTheRestIsUngrouped() async {
        let t = FakeTransport()
        t.on("/containers/json", fixture: "docker-containers-labeled.json")
        let board = await Engine(transport: t).refresh([docker], secrets: [:]).snapshot.board
        #expect(board?.sections.map(\.name) == ["Docker host"])
        #expect(board?.sections[0].host == "192.168.1.20")
        #expect(board?.sections[0].stacks.map(\.name) == ["media", "Ungrouped"])
        #expect(board?.sections[0].stacks.map(\.running) == [1, 2])
        #expect(board?.sections[0].stacks[1].tiles.map(\.name) == ["db", "web"])
    }

    @Test func stoppedContainersAreAskedFor() async {
        let t = FakeTransport()
        t.on("/containers/json", fixture: "docker-containers-labeled.json")
        _ = await Engine(transport: t).refresh([docker], secrets: [:])
        #expect(t.requests[0].url?.query?.contains("all=true") == true)
    }

    @Test func portainerEnvironmentsAreServers() async {
        let t = FakeTransport()
        // Routes are matched newest first, so the general one goes first.
        t.on("/api/endpoints", fixture: "portainer-endpoints.json")
        t.on("/api/endpoints/1/docker/containers/json", fixture: "docker-containers-labeled.json")
        t.on("/api/endpoints/2/docker/containers/json", json: #"[{"Image":"jellyfin/jellyfin","Names":["/jellyfin"],"State":"running","Status":"Up","Labels":{"com.docker.compose.project":"av"}}]"#)
        t.on("/api/endpoints/3/docker/containers/json", status: 502, json: "")
        let snap = await Engine(transport: t).refresh([portainer], secrets: [portainer.id: "ptr"]).snapshot
        #expect(snap.instances[0].status == .ok)
        let board = snap.board
        #expect(board?.sections.map(\.name) == ["local", "media-box", "old-pi"])
        #expect(board?.sections.map(\.host) == ["192.168.1.20", "10.0.0.6", "10.0.0.7"])
        #expect(board?.sections.map(\.online) == [true, true, false])
        #expect(board?.sections[1].stacks.map(\.name) == ["av"])
        #expect(board?.sections[2].stacks.isEmpty == true)
        #expect(t.requests.allSatisfy { $0.value(forHTTPHeaderField: "X-API-Key") == "ptr" })
    }

    @Test func komodoIsPreferredWhenSeveralSourcesExist() async {
        let t = FakeTransport()
        t.on("ListStacks", fixture: "komodo-stacks.json")
        t.on("ListServers", fixture: "komodo-servers.json")
        t.on("ListAllDockerContainers", fixture: "komodo-containers-labeled.json")
        t.on("/containers/json", fixture: "docker-containers-labeled.json")
        let komodo = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
        let board = await Engine(transport: t).refresh([docker, komodo], secrets: [:]).snapshot.board
        #expect(board?.sections.map(\.name) == ["media-box", "notflix-server", "old-pi", "Other"])
    }

    @Test func dockerIsUsedWhenKomodoIsDown() async {
        let t = FakeTransport()
        t.on("/containers/json", fixture: "docker-containers-labeled.json")
        let komodo = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
        let board = await Engine(transport: t).refresh([docker, komodo], secrets: [:]).snapshot.board
        #expect(board?.sections.map(\.name) == ["Docker host", "Other"])
    }

    @Test func portainerAuthFailure() async {
        let t = FakeTransport()
        t.on("/api/endpoints", status: 401, json: "")
        #expect(await Engine(transport: t).refresh([portainer], secrets: [:]).snapshot.instances[0].status == .authFailed)
    }

    @Test func connectionTestsForBothSources() async {
        let t = FakeTransport()
        t.on("/api/endpoints", fixture: "portainer-endpoints.json")
        t.on("/containers/json", fixture: "docker-containers-labeled.json")
        #expect(await Engine(transport: t).test(portainer, secret: "ptr") == .success)
        #expect(await Engine(transport: t).test(docker, secret: "") == .success)
    }
}
