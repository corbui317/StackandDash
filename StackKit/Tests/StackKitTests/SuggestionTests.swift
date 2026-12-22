import Foundation
import Testing
@testable import StackKit

struct SuggestionTests {
    let core = Instance(name: "Komodo", kind: .komodo, baseURL: URL(string: "http://100.64.0.5:9120")!)
    let t = FakeTransport()

    init() {
        t.on("ListStacks", json: "[]")
        t.on("ListServers", json: #"[{"id":"s","name":"box","info":{"address":"https://10.0.0.6:8120"}}]"#)
        containers(#"{"server_id":"s","name":"radarr","image":"lscr.io/linuxserver/radarr","state":"running","ports":[{"private_port":7878,"public_port":7879}]}"#,
                   #"{"server_id":"s","name":"blog","image":"ghost:5","state":"running"}"#)
    }

    func containers(_ items: String...) { t.on("ListAllDockerContainers", json: "[" + items.joined(separator: ",") + "]") }
    func snapshot(_ extra: [Instance] = []) async -> Snapshot {
        await Engine(transport: t).refresh([core] + extra, secrets: [:]).snapshot
    }
    func radarr(port: Int) -> Instance { Instance(name: "Movies", kind: .radarr, baseURL: URL(string: "http://10.0.0.6:\(port)")!) }

    @Test func aSupportedContainerNobodyWatchesIsSuggested() async {
        let found = await snapshot().suggestions(dismissed: [])
        #expect(found.map(\.draft.instance.name) == ["radarr"])
        #expect(found.first?.draft.instance.baseURL.absoluteString == "http://10.0.0.6:7879")
        #expect(found.first?.server == "box")
        #expect(found.first?.draft.secret == "")
    }

    @Test func aWatchedContainerIsNotSuggested() async {
        #expect(await snapshot([radarr(port: 7879)]).suggestions(dismissed: []).isEmpty)
    }

    @Test func aHandAddedInstanceThatCannotBeLinkedIsNotSuggestedAgain() async {
        containers(#"{"server_id":"s","name":"radarr","image":"lscr.io/linuxserver/radarr","state":"running"}"#)
        #expect(await snapshot([radarr(port: 7878)]).suggestions(dismissed: []).isEmpty)
    }

    @Test func anAppConfiguredBehindAPathIsNotSuggested() async {
        containers(#"{"server_id":"s","name":"radarr","image":"lscr.io/linuxserver/radarr","state":"running"}"#)
        let app = Instance(name: "Movies", kind: .radarr, baseURL: URL(string: "http://10.0.0.6:7878/radarr")!)
        #expect(await snapshot([app]).suggestions(dismissed: []).isEmpty)
    }

    @Test func dismissedSuggestionsStayGone() async {
        let s = await snapshot()
        let id = s.suggestions(dismissed: []).first!.id
        #expect(s.suggestions(dismissed: [id]).isEmpty)
    }

    @Test func aContainerThatGoesAwayStopsBeingSuggested() async {
        #expect(await snapshot().suggestions(dismissed: []).count == 1)
        containers(#"{"server_id":"s","name":"blog","image":"ghost:5","state":"running"}"#)
        #expect(await snapshot().suggestions(dismissed: []).isEmpty)
    }

    @Test func aNewContainerAppearsAsASuggestionNotAnInstance() async {
        containers()
        let before = await snapshot()
        #expect(before.suggestions(dismissed: []).isEmpty)
        containers(#"{"server_id":"s","name":"plex","image":"plexinc/pms-docker","state":"running"}"#)
        let after = await snapshot()
        #expect(after.suggestions(dismissed: []).map(\.draft.instance.kind) == [.plex])
        #expect(after.instances.map(\.kind) == [.komodo])
    }

    @Test func noTopologyMeansNoSuggestions() {
        #expect(Snapshot().suggestions(dismissed: []).isEmpty)
    }
}
