import Foundation
import Testing
@testable import StackKit

struct BoardControlsTests {
    let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        t.on("ListAllDockerContainers", json: """
        [{"server_id":"s","name":"paperless","image":"ghcr.io/paperless-ngx/paperless-ngx","state":"running","labels":{"com.docker.compose.project":"docs"}},
         {"server_id":"s","name":"paperless-db","image":"postgres:16","state":"exited","labels":{"com.docker.compose.project":"docs"}},
         {"server_id":"s","name":"paperless-redis","image":"docker.io/library/redis:7","state":"running","labels":{"com.docker.compose.project":"docs"}},
         {"server_id":"s","name":"proxy","image":"jc21/nginx-proxy-manager:latest","state":"running","labels":{"com.docker.compose.project":"edge"}},
         {"server_id":"s","name":"blog","image":"ghost:5","state":"running","labels":{"com.docker.compose.project":"edge"}},
         {"server_id":"s","name":"watchtower","image":"containrrr/watchtower","state":"running"}]
        """)
        return t
    }()
    func board() async -> Board {
        var b = await Engine(transport: t).refresh([core], secrets: [:]).snapshot.board!
        b.sections.removeAll { $0.id == "other" }
        return b
    }
    typealias Names = [String: [String]]
    func names(_ b: Board) -> Names {
        Dictionary(uniqueKeysWithValues: b.sections.flatMap(\.stacks).map { ($0.name, $0.tiles.map(\.name)) })
    }

    @Test func databasesCachesProxiesAndHelpersAreInfrastructure() async {
        let infra = await board().sections.flatMap(\.stacks).flatMap(\.tiles).filter { $0.isInfrastructure }.map(\.name)
        #expect(infra == ["paperless-db", "paperless-redis", "proxy", "watchtower"])
    }

    @Test func infrastructureIsHiddenByDefault() async {
        let b = await board().filtered(BoardPrefs(), .all)
        #expect(names(b) == (["docs": ["paperless"], "edge": ["blog"]] as Names))
    }

    @Test func showInfrastructureIsPerStack() async {
        let b0 = await board()
        let docs = b0.sections[0].stacks.first { $0.name == "docs" }!.id
        var prefs = BoardPrefs()
        prefs.showInfrastructure = [docs]
        #expect(names(b0.filtered(prefs, .all)) == (["docs": ["paperless", "paperless-db", "paperless-redis"], "edge": ["blog"]] as Names))
    }

    @Test func hiddenTilesLeaveTheBoardAndShowUnderTheHiddenFilter() async {
        let b0 = await board()
        let blog = b0.sections[0].stacks.first { $0.name == "edge" }!.tiles.first { $0.name == "blog" }!.id
        var prefs = BoardPrefs()
        prefs.hiddenTiles = [blog]
        #expect(names(b0.filtered(prefs, .all))["edge"] == nil)
        #expect(names(b0.filtered(prefs, .hidden)) == (["edge": ["blog"]] as Names))
    }

    @Test func hiddenFilterShowsHiddenInfrastructureToo() async {
        let b0 = await board()
        let db = b0.sections[0].stacks.flatMap(\.tiles).first { $0.name == "paperless-db" }!.id
        var prefs = BoardPrefs()
        prefs.hiddenTiles = [db]
        #expect(names(b0.filtered(prefs, .hidden)) == (["docs": ["paperless-db"]] as Names))
    }

    @Test func problemsOnlyShowsStoppedTilesEvenWhenInfrastructure() async {
        let b = await board().filtered(BoardPrefs(), .problems)
        #expect(names(b) == (["docs": ["paperless-db"]] as Names))
    }

    @Test func problemsOnlyIsEmptyWhenAllIsWell() async {
        t.on("ListAllDockerContainers", json: #"[{"server_id":"s","name":"blog","image":"ghost:5","state":"running"}]"#)
        let b = await board().filtered(BoardPrefs(), .problems)
        #expect(b.sections.flatMap(\.stacks).isEmpty)
    }

    @Test func countsStillCoverEverythingInTheStack() async {
        let docs = await board().filtered(BoardPrefs(), .all).sections[0].stacks.first { $0.name == "docs" }!
        #expect(docs.tiles.count == 1)
        #expect(docs.running == 2)
        #expect(docs.total == 3)
    }

    @Test func infrastructureThatIsAnAppStaysOnTheBoard() async {
        // A configured instance is the point of the tile, whatever its image.
        let tile = Board.Tile(id: "x", name: "Radarr", image: "postgres", status: "", isRunning: true, monogram: "R", kind: .radarr, cards: [Board.Card(id: "c", name: "Radarr", status: .ok, error: nil, isDown: false, figures: [])])
        #expect(tile.isInfrastructure == false)
    }

    @Test func prefsFromBeforeTheNewFieldsStillLoad() throws {
        let old = try JSONDecoder().decode(BoardPrefs.self, from: Data(#"{"topCard":{"a":"b"}}"#.utf8))
        #expect(old.topCard == ["a": "b"])
        #expect(old.hiddenTiles.isEmpty)
    }
}
