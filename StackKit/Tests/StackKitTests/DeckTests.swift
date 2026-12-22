import Foundation
import Testing
@testable import StackKit

struct DeckTests {
    let host = "http://100.64.0.5"
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", fixture: "komodo-servers.json")
        t.on("ListAllDockerContainers", json: """
        [{"server_id":"srv1","name":"radarr","image":"lscr.io/linuxserver/radarr","state":"running","labels":{"com.docker.compose.project":"arr"},"ports":[{"PrivatePort":7878,"PublicPort":7878}]},
         {"server_id":"srv1","name":"radarr-4k","image":"lscr.io/linuxserver/radarr","state":"running","labels":{"com.docker.compose.project":"arr"},"ports":[{"PrivatePort":7878,"PublicPort":7879}]},
         {"server_id":"srv1","name":"sonarr","image":"lscr.io/linuxserver/sonarr","state":"running","labels":{"com.docker.compose.project":"arr"},"ports":[{"PrivatePort":8989,"PublicPort":8989}]}]
        """)
        t.on("/api/v3/queue", fixture: "radarr-queue.json")
        t.on("/api/v3/calendar", json: "[]")
        t.on("/api/v3/wanted/missing", json: #"{"records":[]}"#)
        t.on("/api/v3/health", fixture: "arr-health.json")
        return t
    }()
    var core: Instance { Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "\(host):9120")!) }
    func app(_ name: String, _ kind: AppKind, _ port: Int, host: String? = nil) -> Instance {
        Instance(name: name, kind: kind, baseURL: URL(string: "\(host ?? self.host):\(port)")!)
    }
    func snapshot(_ instances: [Instance], engine: Engine? = nil) async -> Snapshot {
        await (engine ?? Engine(transport: t)).refresh([core] + instances, secrets: [:]).snapshot
    }
    func tiles(_ s: Snapshot, in stack: String) -> [Board.Tile] {
        s.board!.sections.flatMap(\.stacks).first { $0.name == stack }?.tiles ?? []
    }
    var pair: [Instance] { [app("Radarr", .radarr, 7878), app("Radarr 4K", .radarr, 7879)] }

    @Test func instancesOfOneAppInAStackBecomeOneDeckWithAllFirst() async {
        let s = await snapshot(pair + [app("Sonarr", .sonarr, 8989)])
        let tiles = tiles(s, in: "arr")
        #expect(tiles.map(\.name) == ["Radarr", "Sonarr"])
        #expect(tiles[0].deck.map(\.name) == ["All", "Radarr", "Radarr 4K"])
        #expect(tiles[1].deck.map(\.name) == ["Sonarr"])
    }

    @Test func allCardCombinesTheNumbers() async {
        let all = await tiles(snapshot(pair), in: "arr")[0].deck[0]
        #expect(all.figures.map(\.label) == ["Queue", "Health"])
        #expect(all.figures.map(\.text) == ["4", "2 warnings"])
        #expect(all.status == .ok)
    }

    @Test func percentagesAverage() {
        #expect(Figure.combine([Figure(label: "CPU", value: 10, total: nil, style: .percent), Figure(label: "CPU", value: 30, total: nil, style: .percent)])?.text == "20%")
        #expect(Figure.combine([.count("Running", 3, of: 4), .count("Running", 1, of: 2)])?.text == "4 of 6")
    }

    @Test func aDownInstanceMarksTheDeckEvenWhenItIsNotOnTop() async {
        let p = pair // the same instances each time, so their history carries over
        let clock = Clock()
        let timed = Engine(transport: t, now: { clock.date })
        _ = await snapshot(p, engine: timed)
        t.on(":7879/api/v3", status: 401, json: "")
        for _ in 0..<2 {
            clock.date += 60
            _ = await snapshot(p, engine: timed)
        }
        clock.date += 60
        let tile = await tiles(snapshot(p, engine: timed), in: "arr")[0]
        #expect(tile.deck.map(\.status) == [.authFailed, .ok, .authFailed])
        #expect(tile.anyProblem)
        #expect(tile.deck[0].figures.map(\.text) == ["2", "1 warning"])
    }

    @Test func healthyDeckHasNoProblem() async {
        #expect(await tiles(snapshot(pair), in: "arr")[0].anyProblem == false)
    }

    @Test func instancesNotOnAServerAreDeckedInOther() async {
        let s = await snapshot([app("A", .radarr, 7878, host: "http://10.9.9.1"), app("B", .radarr, 7878, host: "http://10.9.9.2")])
        let other = s.board!.sections.first { $0.name == "Other" }!.stacks[0].tiles
        #expect(other.map(\.name) == ["Komodo", "Radarr"])
        #expect(other[1].deck.map(\.name) == ["All", "A", "B"])
    }

    @Test func aSingleInstanceHasNoAllCard() async {
        #expect(await tiles(snapshot([app("Radarr", .radarr, 7878)]), in: "arr")[0].deck.map(\.name) == ["Radarr"])
    }
}

struct BoardPrefsTests {
    let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))

    @Test func theTopCardIsRememberedAcrossLaunches() throws {
        var prefs = BoardPrefs()
        prefs.topCard["deck/arr/radarr"] = "card-2"
        try store.saveBoardPrefs(prefs)
        #expect(try store.loadBoardPrefs().topCard["deck/arr/radarr"] == "card-2")
    }

    @Test func aMissingOrUnreadableFileMeansDefaults() throws {
        #expect(try store.loadBoardPrefs() == BoardPrefs())
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("nope".utf8).write(to: store.directory.appendingPathComponent("board.json"))
        #expect(store.openBoardPrefs().prefs == BoardPrefs())
    }

    @Test func aCardThatNoLongerExistsFallsBackToTheFirst() {
        var prefs = BoardPrefs()
        prefs.topCard["t"] = "gone"
        let cards = [Board.Card.stub("all"), Board.Card.stub("x")]
        #expect(prefs.topIndex(of: "t", in: cards) == 0)
        prefs.topCard["t"] = "x"
        #expect(prefs.topIndex(of: "t", in: cards) == 1)
    }
}

extension Board.Card {
    static func stub(_ id: String) -> Board.Card { .init(id: id, name: id, status: .ok, error: nil, isDown: false, figures: []) }
}
