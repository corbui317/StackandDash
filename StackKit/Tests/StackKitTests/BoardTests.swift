import Foundation
import Testing
@testable import StackKit

struct BoardTests {
    let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("ListStacks", fixture: "komodo-stacks.json")
        t.on("ListServers", fixture: "komodo-servers.json")
        t.on("ListAllDockerContainers", fixture: "komodo-containers-labeled.json")
        return t
    }()
    /// The Komodo instance is itself an app with no container here, so it sits in "Other" after the servers.
    func board() async -> Board {
        var b = await Engine(transport: t).refresh([core], secrets: [core.id: "k\ns"]).snapshot.board!
        #expect(b.sections.last?.name == "Other")
        b.sections.removeLast()
        return b
    }

    @Test func serversAreSectionsInNameOrder() async {
        let b = await board()
        #expect(b.sections.map(\.name) == ["media-box", "notflix-server", "old-pi"])
        #expect(b.sections.map(\.host) == ["10.0.0.6", "100.64.0.5", "10.0.0.7"])
        #expect(b.sections.map(\.online) == [true, true, false])
    }

    @Test func containersGroupIntoStacksWithRunningCounts() async {
        let s = await board().sections[1]
        #expect(s.stacks.map(\.name) == ["plex-automation", "Ungrouped"])
        #expect(s.stacks.map(\.running) == [2, 1])
        #expect(s.stacks.map(\.total) == [3, 1])
        #expect(s.stacks[0].tiles.map(\.name) == ["plex", "radarr", "radarr-4k"])
        #expect(s.stacks[0].tiles.map(\.isRunning) == [true, true, false])
        #expect(s.running == 3)
        #expect(s.total == 4)
    }

    @Test func serverWithNoContainersStillHasASection() async {
        #expect(await board().sections[2].stacks.isEmpty)
    }

    @Test func tilesCarryAMonogram() async {
        let tiles = await board().sections[1].stacks[0].tiles
        #expect(tiles.map(\.monogram) == ["P", "R", "R4"])
    }

    @Test func nothingConfiguredMeansNoBoard() async {
        #expect(await Engine(transport: t).refresh([], secrets: [:]).snapshot.board == nil)
    }

    @Test func containersOnAnUnknownServerGetASectionNamedAfterIt() async {
        t.on("ListServers", json: "[]")
        let b = await board()
        #expect(b.sections.map(\.name) == ["srv1", "srv2"])
    }

    @Test func unreachableKomodoKeepsTheLastBoard() async {
        let engine = Engine(transport: t)
        _ = await engine.refresh([core], secrets: [:])
        t.fail(.timedOut)
        #expect(await engine.refresh([core], secrets: [:]).snapshot.board?.sections.count == 4)
    }
}
