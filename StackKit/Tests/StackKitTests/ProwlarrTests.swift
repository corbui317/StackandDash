import Foundation
import Testing
@testable import StackKit

struct ProwlarrTests {
    let i = Instance(name: "Prowlarr", kind: .prowlarr, baseURL: URL(string: "http://nas.local:9696")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("/api/v1/indexer", fixture: "prowlarr-indexers.json")
        t.on("/api/v1/indexerstatus", fixture: "prowlarr-status.json")
        t.on("/api/v1/health", fixture: "arr-health.json")
        return t
    }()
    func refresh() async -> InstanceSnapshot {
        await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot.instances[0]
    }

    @Test func indexersWithStatusAndRecentFailures() async {
        let d = await refresh().data?.prowlarr
        #expect(d?.indexers.map(\.name) == ["Example Torrents", "Example Usenet", "Old Indexer"])
        #expect(d?.indexers.map(\.state) == [.healthy, .failing, .disabled])
        #expect(d?.indexers[1].lastFailure == Date(timeIntervalSince1970: 999_600))
        #expect(d?.health.count == 1)
    }

    @Test func authFailure() async {
        t.on("http", status: 401, json: "")
        #expect(await refresh().status == .authFailed)
    }

    @Test func malformed() async {
        t.on("/api/v1/indexerstatus", json: "{}")
        #expect(await refresh().status == .unreachable)
    }

    @Test func unreachable() async {
        t.fail(.cannotFindHost)
        #expect(await refresh().status == .unreachable)
    }
}
