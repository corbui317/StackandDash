import Foundation
import Testing
@testable import StackKit

struct TautulliTests {
    let i = Instance(name: "Tautulli", kind: .tautulli, baseURL: URL(string: "http://nas.local:8181")!)
    let t: FakeTransport = {
        let t = FakeTransport()
        t.on("cmd=get_history", fixture: "tautulli-history.json")
        t.on("cmd=get_home_stats", fixture: "tautulli-stats.json")
        return t
    }()
    func refresh() async -> InstanceSnapshot {
        await Engine(transport: t).refresh([i], secrets: [i.id: "topsecret"]).snapshot.instances[0]
    }

    @Test func historyStatsAndTops() async {
        let d = await refresh().data?.tautulli
        #expect(d?.history.map(\.title) == ["Pioneer One - Earthfall", "Sintel"])
        #expect(d?.history[0].date == Date(timeIntervalSince1970: 1000))
        #expect(d?.totalPlays == 1234)
        #expect(d?.totalDuration == "41 days 3 hrs")
        #expect(d?.topUsers.map(\.name) == ["alex", "sam"])
        #expect(d?.topMovies.map(\.plays) == [12])
        #expect(d?.topShows.map(\.name) == ["Pioneer One"])
    }

    @Test func invalidKeyInA200IsAuthFailure() async {
        t.on("cmd=get_history", json: #"{"response":{"result":"error","message":"Invalid apikey","data":{}}}"#)
        #expect(await refresh().status == .authFailed)
    }

    @Test func malformed() async {
        t.on("cmd=get_home_stats", json: "[]")
        #expect(await refresh().status == .unreachable)
    }

    @Test func unreachableErrorNeverContainsTheKey() async {
        t.on("cmd=get_history", json: #"{"response":{"result":"error","message":"boom for topsecret"}}"#)
        let s = await refresh()
        #expect(s.error == "boom for •••")
    }
}
