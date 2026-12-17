import Foundation
import Testing
@testable import StackKit

struct OverviewTests {
    @Test func greenThenYellowOnFirstFailureThenRedWhenDown() async {
        let t = radarrTransport()
        let i = radarr()
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        #expect(await engine.refresh([i], secrets: [:]).snapshot.health == .green)
        t.fail(.timedOut)
        #expect(await engine.refresh([i], secrets: [:]).snapshot.health == .yellow)
        clock.date += 10
        #expect(await engine.refresh([i], secrets: [:]).snapshot.health == .red)
    }

    @Test func authFailureIsRedOnceItPersists() async {
        let t = FakeTransport()
        t.on("http", status: 401, json: "")
        let i = radarr()
        let clock = Clock()
        let engine = Engine(transport: t, now: { clock.date })
        _ = await engine.refresh([i], secrets: [:])
        clock.date += 10
        #expect(await engine.refresh([i], secrets: [:]).snapshot.health == .red)
    }

    @Test func streamsMergeAcrossPlexInstances() async {
        let t = FakeTransport()
        t.on("/status/sessions", fixture: "plex-sessions.json")
        t.on("/library/sections", fixture: "plex-sections.json")
        t.on("/library/recentlyAdded", fixture: "plex-recent.json")
        let a = Instance(name: "Home", kind: .plex, baseURL: URL(string: "http://a.local")!)
        let b = Instance(name: "Cabin", kind: .plex, baseURL: URL(string: "http://b.local")!)
        let streams = await Engine(transport: t).refresh([a, b], secrets: [:]).snapshot.streams
        #expect(streams.map(\.instance.name) == ["Home", "Cabin"])
    }
}
