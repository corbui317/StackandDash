import Foundation
import Testing
@testable import StackKit

struct HealthTests {
    @Test func downOnlyAfterTwoConsecutiveFailures() async {
        let t = radarrTransport()
        let i = radarr()
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        t.fail(.timedOut)
        #expect(await engine.refresh([i], secrets: [:]).snapshot.instances[0].isDown == false)
        clock.date += 10
        #expect(await engine.refresh([i], secrets: [:]).snapshot.instances[0].isDown)
        clock.date += 10
        t.recover()
        #expect(await engine.refresh([i], secrets: [:]).snapshot.instances[0].isDown == false)
        t.fail(.timedOut)
        #expect(await engine.refresh([i], secrets: [:]).snapshot.instances[0].isDown == false)
    }

    @Test func failureCountSurvivesRelaunch() async {
        let t = radarrTransport()
        t.fail(.timedOut)
        let i = radarr()
        let saved = await Engine(transport: t).refresh([i], secrets: [:]).snapshot
        #expect(await Engine(transport: t, snapshot: saved, now: { Date() + 60 }).refresh([i], secrets: [:]).snapshot.instances[0].isDown)
    }

    @Test func oneBannerWhenEveryInstanceOnAHostFails() async {
        let t = radarrTransport()
        t.fail(.cannotConnectToHost)
        let a = radarr("A"), b = radarr("B", url: "http://nas.local:7879")
        let snap = await Engine(transport: t).refresh([a, b], secrets: [:]).snapshot
        #expect(snap.unreachableHosts == ["nas.local"])
    }

    @Test func noBannerWhenOneInstanceOnTheHostWorks() async {
        let t = radarrTransport()
        t.on(":7879", status: 500, json: "")
        let a = radarr("A"), b = radarr("B", url: "http://nas.local:7879")
        let snap = await Engine(transport: t).refresh([a, b], secrets: [:]).snapshot
        #expect(snap.instances.map(\.status) == [.ok, .unreachable])
        #expect(snap.unreachableHosts.isEmpty)
    }

    @Test func authFailuresDoNotMakeAHostBanner() async {
        let t = FakeTransport()
        t.on("/api/v3", status: 401, json: "{}")
        let a = radarr("A"), b = radarr("B", url: "http://nas.local:7879")
        #expect(await Engine(transport: t).refresh([a, b], secrets: [:]).snapshot.unreachableHosts.isEmpty)
    }

    @Test func staleDataKeepsItsAsOfTime() async {
        let t = radarrTransport()
        let i = radarr()
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        _ = await engine.refresh([i], secrets: [:])
        clock.date += 120
        t.fail(.timedOut)
        let s = await engine.refresh([i], secrets: [:]).snapshot.instances[0]
        #expect(s.status == .unreachable)
        #expect(s.data?.arr?.queue.count == 2)
        #expect(s.asOf == Date(timeIntervalSince1970: 1_000_000))
    }
}

final class Clock: @unchecked Sendable {
    var date = Date(timeIntervalSince1970: 1_000_000)
}
