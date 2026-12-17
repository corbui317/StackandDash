import Foundation
import Testing
@testable import StackKit

struct RestartTests {
    let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
    let t = FakeTransport()

    init() {
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"srv1","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: #"[{"server_id":"srv1","name":"blog","image":"ghost:5","state":"running"}]"#)
    }

    func tiles(_ board: Board?) -> [Board.Tile] { board?.sections.flatMap(\.stacks).flatMap(\.tiles) ?? [] }

    @Test func komodoManagedContainersCanBeRestartedThroughKomodo() async {
        let snap = await Engine(transport: t).refresh([core], secrets: [:]).snapshot
        let blog = tiles(snap.board).first { $0.name == "blog" }
        #expect(blog?.restart == Board.RestartTarget(instance: core.id, action: .restartContainer(server: "srv1", name: "blog")))
    }

    @Test func containersFromOtherSourcesHaveNoRestart() async {
        let docker = Instance(name: "Docker", kind: .docker, baseURL: URL(string: "http://10.0.0.6:2375")!)
        t.on("containers/json", json: #"[{"Id":"abc","Names":["/blog"],"Image":"ghost:5","State":"running","Status":"Up"}]"#)
        let snap = await Engine(transport: t).refresh([docker], secrets: [:]).snapshot
        let all = tiles(snap.board)
        #expect(all.contains { $0.name == "blog" })
        #expect(all.allSatisfy { $0.restart == nil })
    }

    @Test func theRestartGoesThroughTheEngineToKomodo() async {
        let engine = Engine(transport: t)
        t.on("RestartContainer", json: "{}")
        let result = await engine.perform(.restartContainer(server: "srv1", name: "blog"), on: core, secret: "k\ns")
        #expect(result == .success)
        #expect(t.requests.contains { $0.url?.absoluteString.hasSuffix("/execute") == true })
    }

    @Test func aReadOnlyKomodoRefusesTheRestart() async {
        var locked = core
        locked.readOnly = true
        let result = await Engine(transport: t).perform(.restartContainer(server: "srv1", name: "blog"), on: locked, secret: "k\ns")
        #expect(result != .success)
    }
}
