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

    /// Komodo answers once, then twice not: it is down and its machines are not known to be up.
    func coreDown(_ containers: String, extra: [Instance] = []) async -> Snapshot {
        let t = FakeTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: containers)
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        _ = await engine.refresh([core] + extra, secrets: [:])
        t.fail(.cannotConnectToHost)
        clock.date += 10
        _ = await engine.refresh([core] + extra, secrets: [:])
        clock.date += 10
        return await engine.refresh([core] + extra, secrets: [:]).snapshot
    }

    @Test func aRunningContainerOnAnOfflineServerIsNotHealthy() async {
        let board = await coreDown(#"[{"server_id":"s","name":"web","image":"ghost:5","state":"running"}]"#).board!
        let tile = board.stacks[0].stack.tiles[0]
        #expect(tile.isRunning)
        #expect(tile.health == .red)
    }

    @Test func anAppThatAnswersIsHealthyWhileKomodoIsDown() async {
        let app = radarr(url: "http://10.0.0.6:7878")
        let t = radarrTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: #"[{"server_id":"s","name":"radarr","image":"linuxserver/radarr","state":"running","ports":[{"PrivatePort":7878,"PublicPort":7878}]}]"#)
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        _ = await engine.refresh([core, app], secrets: [:])
        t.on("/read", status: 500, json: "")
        clock.date += 10
        _ = await engine.refresh([core, app], secrets: [:])
        clock.date += 10
        let board = await engine.refresh([core, app], secrets: [:]).snapshot.board!
        #expect(!board.sections[0].online)
        #expect(board.stacks[0].stack.tiles[0].health == .green)
    }

    @Test func aRunningContainerWhoseAppIsDownIsUnhealthyEverywhere() async {
        let t = radarrTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: #"[{"server_id":"s","name":"radarr","image":"linuxserver/radarr","state":"running","ports":[{"PrivatePort":7878,"PublicPort":7878}]}]"#)
        let app = radarr(url: "http://10.0.0.6:7878")
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        _ = await engine.refresh([core, app], secrets: [:])
        t.on("/api/v3/", status: 500, json: "")
        clock.date += 10
        _ = await engine.refresh([core, app], secrets: [:])
        clock.date += 10
        let snap = await engine.refresh([core, app], secrets: [:]).snapshot
        let board = snap.board!
        let tile = board.stacks[0].stack.tiles[0]
        #expect(tile.isRunning)
        #expect(tile.health == .red)
        #expect(board.filtered(BoardPrefs(), .problems).stacks.count == 1)
        #expect(snap.menuProblems(hiding: []).map(\.name) == ["Radarr"])
        // Hiding silences stopped containers, not outages.
        #expect(snap.menuProblems(hiding: [tile.id]).map(\.state) == ["is down"])
    }

    @Test func aHiddenStoppedContainerIsLeftOutOfTheMenuBar() async {
        let b = await board(#"[{"server_id":"s","name":"db","image":"ghost:5","state":"exited"},{"server_id":"s","name":"web","image":"ghost:5","state":"exited"}]"#)
        let db = b.stacks[0].stack.tiles.first { $0.name == "db" }!.id
        #expect(b.problems(hiding: [db]).map(\.name) == ["web"])
    }

    @Test func aHiddenAppThatOnlyNeedsAttentionIsLeftOutOfTheMenuBar() async {
        let t = radarrTransport()
        t.on("/api/v3/", status: 401, json: "")
        let board = await Engine(transport: t).refresh([radarr()], secrets: [:]).snapshot.board!
        #expect(board.problems(hiding: [board.stacks[0].stack.tiles[0].id]).isEmpty)
    }

    @Test func theSummaryMentionsStoppedContainersThatAreNotHidden() async {
        let t = FakeTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: #"[{"server_id":"s","name":"db","image":"ghost:5","state":"exited"}]"#)
        let snap = await Engine(transport: t).refresh([core], secrets: [:]).snapshot
        #expect(snap.healthSummary(hiding: []) == "1 container is stopped")
        #expect(snap.healthSummary(hiding: [snap.board!.stacks[0].stack.tiles[0].id]) == "All services are OK")
        #expect(snap.health == .green)
    }

    @Test func aSourceThatNeverAnsweredIsStillListedWithoutABoard() async {
        let t = FakeTransport()
        t.fail(.cannotConnectToHost)
        let portainer = Instance(name: "Portainer", kind: .portainer, baseURL: URL(string: "https://10.0.0.6:9443")!)
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        _ = await engine.refresh([portainer], secrets: [portainer.id: "k"])
        clock.date += 10
        let snap = await engine.refresh([portainer], secrets: [portainer.id: "k"]).snapshot
        #expect(snap.board == nil)
        #expect(snap.menuProblems(hiding: []).map(\.line) == ["Portainer is down"])
    }
}
