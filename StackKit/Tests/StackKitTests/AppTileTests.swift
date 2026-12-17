import Foundation
import Testing
@testable import StackKit

struct AppTileTests {
    let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("ListStacks", fixture: "komodo-stacks.json")
        t.on("ListServers", fixture: "komodo-servers.json")
        t.on("ListAllDockerContainers", fixture: "komodo-containers-labeled.json")
        t.on("/api/v3/queue", fixture: "radarr-queue.json")
        t.on("/api/v3/calendar", json: "[]")
        t.on("/api/v3/wanted/missing", json: #"{"records":[]}"#)
        t.on("/api/v3/health", fixture: "arr-health.json")
        t.on("/status/sessions", fixture: "plex-sessions.json")
        t.on("/library/sections", fixture: "plex-sections.json")
        t.on("/library/recentlyAdded", fixture: "plex-recent.json")
        return t
    }()
    func radarrAt(_ url: String, name: String = "Radarr") -> Instance { Instance(name: name, kind: .radarr, baseURL: URL(string: url)!) }
    func board(_ instances: [Instance]) async -> Board {
        await Engine(transport: t).refresh([core] + instances, secrets: [:]).snapshot.board!
    }
    func tiles(_ b: Board, _ stack: String) -> [Board.Tile] {
        b.sections.flatMap(\.stacks).first { $0.name == stack }?.tiles ?? []
    }

    @Test func instanceReplacesItsContainersBasicTileInTheRightStack() async {
        let b = await board([radarrAt("http://100.64.0.5:7878")])
        let stack = tiles(b, "plex-automation")
        #expect(stack.map(\.name) == ["plex", "Radarr", "radarr-4k"])
        #expect(stack[1].cards.map(\.name) == ["Radarr"])
        #expect(stack[0].cards.isEmpty)
    }

    @Test func instanceOnAnotherHostGoesToOther() async {
        let b = await board([radarrAt("http://10.9.9.9:7878")])
        let other = b.sections.first { $0.name == "Other" }
        #expect(other?.stacks.flatMap(\.tiles).map(\.name) == ["Komodo", "Radarr"])
        #expect(tiles(b, "plex-automation").map(\.name) == ["plex", "radarr", "radarr-4k"])
    }

    @Test func wrongPortDoesNotLink() async {
        let b = await board([radarrAt("http://100.64.0.5:9999")])
        #expect(b.sections.contains { $0.name == "Other" })
    }

    @Test func exactPortBeatsADefaultPortGuess() async {
        // radarr-4k publishes nothing (host networking), so only the default port could link it.
        let b = await board([radarrAt("http://100.64.0.5:7878")])
        #expect(tiles(b, "plex-automation").map(\.cards.isEmpty) == [true, false, true])
    }

    @Test func komodoItselfIsAnAppTileInOther() async {
        #expect(await board([]).sections.contains { $0.name == "Other" && $0.stacks.flatMap(\.tiles).first?.cards.first?.name == "Komodo" })
    }

    @Test func radarrFigures() async {
        let card = await tiles(board([radarrAt("http://100.64.0.5:7878")]), "plex-automation")[1].cards[0]
        #expect(card.figures.map(\.label) == ["Queue", "Health"])
        #expect(card.figures.map(\.text) == ["2", "1 warning"])
    }

    @Test func plexAndKomodoFigures() async {
        let plex = Instance(name: "Plex", kind: .plex, baseURL: URL(string: "http://100.64.0.5:32400")!)
        let b = await board([plex])
        #expect(tiles(b, "plex-automation")[0].cards[0].figures.map(\.text) == ["1", "2"])
        let komodo = b.sections.first { $0.name == "Other" }!.stacks[0].tiles[0].cards[0]
        #expect(komodo.figures.map(\.label) == ["Running", "Updates"])
    }

    @Test func glancesFigures() async {
        t.on("/api/4/cpu", fixture: "glances-cpu.json")
        t.on("/api/4/mem", fixture: "glances-mem.json")
        t.on("/api/4/fs", fixture: "glances-fs.json")
        t.on("/api/4/network", fixture: "glances-network.json")
        let glances = Instance(name: "NAS", kind: .glances, baseURL: URL(string: "http://100.64.0.5:61208")!)
        let b = await board([glances])
        let card = b.sections.first { $0.name == "Other" }!.stacks[0].tiles.first { $0.cards[0].name == "NAS" }!.cards[0]
        #expect(card.figures.map(\.text) == ["13%", "43%"])
    }

    @Test func downInstanceShowsItsStatusInsteadOfFigures() async {
        let r = radarrAt("http://100.64.0.5:7878")
        let engine = Engine(transport: t)
        _ = await engine.refresh([core, r], secrets: [:])
        t.on("/api/v3", status: 401, json: "")
        let card = await engine.refresh([core, r], secrets: [:]).snapshot.board!.sections.flatMap(\.stacks).flatMap(\.tiles).flatMap(\.cards).first { $0.name == "Radarr" }!
        #expect(card.status == .authFailed)
        #expect(card.error != nil)
    }

    @Test func boardExistsWithInstancesButNoTopologySource() async {
        let snap = await Engine(transport: radarrTransport()).refresh([radarr()], secrets: [:]).snapshot
        #expect(snap.board?.sections.map(\.name) == ["Other"])
    }
}
