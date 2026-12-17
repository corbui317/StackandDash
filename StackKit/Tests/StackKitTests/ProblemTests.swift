import Foundation
import Testing
@testable import StackKit

struct ProblemTests {
    let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)

    func board(_ containers: String, extra: [Instance] = [], t: FakeTransport = FakeTransport()) async -> Board {
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: containers)
        return await Engine(transport: t).refresh([core] + extra, secrets: [:]).snapshot.board!
    }

    @Test func aStoppedContainerIsListedWithItsServerAndStack() async {
        let b = await board(#"[{"server_id":"s","name":"db","image":"ghost:5","state":"exited","labels":{"com.docker.compose.project":"blog"}},{"server_id":"s","name":"web","image":"ghost:5","state":"running","labels":{"com.docker.compose.project":"blog"}}]"#)
        #expect(b.problems.map(\.line) == ["box > blog: db is stopped"])
    }

    @Test func aDownAppIsListedByItsOwnName() async {
        let t = FakeTransport()
        t.fail(.cannotConnectToHost)
        t.on("ListStacks", json: "[]")
        let down = Instance(name: "Movies", kind: .radarr, baseURL: URL(string: "http://10.0.0.6:7878")!)
        let engine = Engine(transport: t)
        _ = await engine.refresh([down], secrets: [:])
        let snap = await engine.refresh([down], secrets: [:], interval: 0).snapshot
        #expect(snap.board?.problems.map(\.line) == ["Other > Apps not found on a server: Movies is down"])
    }

    @Test func aHealthyBoardHasNoProblems() async {
        let b = await board(#"[{"server_id":"s","name":"web","image":"ghost:5","state":"running"}]"#)
        #expect(b.problems.isEmpty)
    }
}
