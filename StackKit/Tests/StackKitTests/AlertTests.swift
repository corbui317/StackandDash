import Foundation
import Testing
@testable import StackKit

struct AlertTests {
    let t = radarrTransport()
    let i = radarr()

    @Test func downOnceOnSecondFailureThenRecoveredOnce() async {
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        func kinds() async -> [AlertKind] {
            clock.date += 10
            return await engine.refresh([i], secrets: [:]).alerts.map(\.kind)
        }
        #expect(await kinds() == [])
        t.fail(.timedOut)
        #expect(await kinds() == [])
        #expect(await kinds() == [.down])
        #expect(await kinds() == [])
        t.recover()
        #expect(await kinds() == [.recovered])
        #expect(await kinds() == [])
    }

    @Test func oneFailureThenSuccessIsSilent() async {
        let engine = Engine(transport: t)
        t.fail(.timedOut)
        _ = await engine.refresh([i], secrets: [:])
        t.recover()
        #expect(await engine.refresh([i], secrets: [:]).alerts.isEmpty)
    }

    @Test func failedDownloadAlertsOnceWhenItStartsFailing() async {
        let engine = Engine(transport: t)
        _ = await engine.refresh([i], secrets: [:])
        t.on("/api/v3/queue", json: #"{"records":[{"id":101,"status":"failed","movie":{"title":"Sintel"}}]}"#)
        let alerts = await engine.refresh([i], secrets: [:]).alerts
        #expect(alerts.map(\.kind) == [.failedDownload])
        #expect(alerts.first?.body == "Sintel")
        #expect(await engine.refresh([i], secrets: [:]).alerts.isEmpty)
    }

    @Test func alreadyFailedWhenFirstSeenIsSilent() async {
        t.on("/api/v3/queue", json: #"{"records":[{"id":101,"status":"failed"}]}"#)
        #expect(await Engine(transport: t).refresh([i], secrets: [:]).alerts.isEmpty)
    }

    @Test func newSeerrRequestAlertsButExistingOnesDoNot() async {
        let t = FakeTransport()
        let s = Instance(name: "Requests", kind: .seerr, baseURL: URL(string: "http://nas.local:5055")!)
        t.on("take=20", fixture: "seerr-recent.json")
        t.on("filter=pending", fixture: "seerr-pending.json")
        t.on("/api/v1/movie/45745", json: #"{"title":"Sintel"}"#)
        t.on("/api/v1/movie/7", json: #"{"title":"Big Buck Bunny"}"#)
        let engine = Engine(transport: t)
        #expect(await engine.refresh([s], secrets: [:]).alerts.isEmpty)
        t.on("filter=pending", json: #"{"results":[{"id":32,"status":1,"type":"movie","media":{"tmdbId":7},"requestedBy":{"displayName":"sam"}},{"id":31,"status":1,"type":"movie","media":{"tmdbId":45745},"requestedBy":{"displayName":"alex"}}]}"#)
        let alerts = await engine.refresh([s], secrets: [:]).alerts
        #expect(alerts.map(\.kind) == [.newRequest])
        #expect(alerts.first?.body == "sam requested Big Buck Bunny")
        #expect(await engine.refresh([s], secrets: [:]).alerts.isEmpty)
    }

    /// Bug 1: adding three drafts at once (DraftReviewSheet calls save, and so refresh, once per draft) checks an
    /// unreachable one three times within a second. One outage observed in one burst is not two failed polls.
    @Test func refreshesInOneBurstDoNotMarkDown() async {
        let clock = Date(timeIntervalSince1970: 1_000_000)
        let engine = Engine(transport: t, now: { clock })
        t.fail(.cannotConnectToHost)
        var alerts: [AlertKind] = []
        for _ in 0..<3 { alerts += await engine.refresh([i], secrets: [:]).alerts.map(\.kind) }
        let down = await engine.snapshot.instances[0].isDown
        #expect([alerts.contains(.down), down] == [false, false])
    }

    @Test func mutedTypeIsSilentForThatInstanceOnly() async {
        var muted = i
        muted.mutedAlerts = [.down]
        let other = radarr("Other", url: "http://other.local:7878")
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        t.fail(.timedOut)
        _ = await engine.refresh([muted, other], secrets: [:])
        clock.date += 10
        #expect(await engine.refresh([muted, other], secrets: [:]).alerts.map(\.instanceName) == ["Other"])
    }
}
