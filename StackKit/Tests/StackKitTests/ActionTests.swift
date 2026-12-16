import Foundation
import Testing
@testable import StackKit

struct ActionTests {
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("http", json: "{}")
        return t
    }()

    func body(_ index: Int = 0) -> NSDictionary? {
        t.requests[index].httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? NSDictionary }
    }

    @Test func searchMissingMovie() async {
        let result = await Engine(transport: t).perform(.searchMissing(id: 21), on: radarr(), secret: "k")
        #expect(result == .success)
        #expect(t.requests[0].httpMethod == "POST")
        #expect(t.requests[0].url?.path == "/api/v3/command")
        #expect(body() == ["name": "MoviesSearch", "movieIds": [21]])
    }

    @Test func searchMissingEpisode() async {
        let i = Instance(name: "TV", kind: .sonarr, baseURL: URL(string: "http://nas.local:8989")!)
        _ = await Engine(transport: t).perform(.searchMissing(id: 299), on: i, secret: "k")
        #expect(body() == ["name": "EpisodeSearch", "episodeIds": [299]])
    }

    @Test func removeQueueItem() async {
        let result = await Engine(transport: t).perform(.removeQueueItem(id: 101), on: radarr(), secret: "k")
        #expect(result == .success)
        #expect(t.requests[0].httpMethod == "DELETE")
        #expect(t.requests[0].url?.absoluteString == "http://nas.local:7878/api/v3/queue/101?blocklist=false&removeFromClient=true")
    }

    @Test func serverErrorIsReported() async {
        t.on("/api/v3/queue/101", status: 500, json: "")
        let result = await Engine(transport: t).perform(.removeQueueItem(id: 101), on: radarr(), secret: "k")
        #expect(result == .failure("The server answered with HTTP 500."))
    }

    @Test(arguments: [Action.searchMissing(id: 1), .removeQueueItem(id: 1)])
    func readOnlyRefusesWithoutSendingAnything(action: Action) async {
        var i = radarr()
        i.readOnly = true
        let result = await Engine(transport: t).perform(action, on: i, secret: "k")
        #expect(result == .failure("Radarr is read-only. Turn off Read-only in Settings to allow actions."))
        #expect(t.requests.isEmpty)
    }
}
