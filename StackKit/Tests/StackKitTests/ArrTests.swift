import Foundation
import Testing
@testable import StackKit

struct ArrTests {
    let movies = radarr("Radarr 4K")
    let shows = Instance(name: "TV", kind: .sonarr, baseURL: URL(string: "http://nas.local:8989")!)

    func snapshot() async -> Snapshot {
        let t = FakeTransport()
        t.on(":7878/api/v3/queue", fixture: "radarr-queue.json")
        t.on(":7878/api/v3/calendar", fixture: "radarr-calendar.json")
        t.on(":7878/api/v3/wanted/missing", fixture: "radarr-missing.json")
        t.on(":7878/api/v3/health", fixture: "arr-health.json")
        t.on(":8989/api/v3/queue", fixture: "sonarr-queue.json")
        t.on(":8989/api/v3/calendar", fixture: "sonarr-calendar.json")
        t.on(":8989/api/v3/wanted/missing", fixture: "sonarr-missing.json")
        t.on(":8989/api/v3/health", json: "[]")
        let clock = Clock()
        return await Engine(transport: t, now: { clock.date }).refresh([movies, shows], secrets: [:]).snapshot
    }

    @Test func queueMergesInstancesAndTagsEachItem() async {
        let queue = await snapshot().queue()
        #expect(queue.map(\.item.title) == ["Sintel", "Tears of Steel", "Pioneer One"])
        #expect(queue.map(\.instance.name) == ["Radarr 4K", "Radarr 4K", "TV"])
        #expect(queue[2].item.subtitle == "S01E02 · The Man from Mars")
    }

    @Test func filterShowsOneInstance() async {
        let queue = await snapshot().queue(only: shows.id)
        #expect(queue.map(\.item.id) == [55])
    }

    @Test func calendarMergesByDate() async {
        let calendar = await snapshot().calendar(now: Clock().date)
        #expect(calendar.map(\.item.title) == ["Big Buck Bunny", "Pioneer One"])
        #expect(calendar.map(\.instance.name) == ["Radarr 4K", "TV"])
        #expect(calendar[0].item.date == Date(timeIntervalSince1970: 12 * 86400))
    }

    @Test func missingAndHealthArePerInstance() async {
        let snap = await snapshot()
        #expect(snap.instances[0].data?.arr?.missing.map(\.title) == ["Elephants Dream"])
        #expect(snap.instances[1].data?.arr?.missing.map(\.subtitle) == ["S01E01 · Earthfall"])
        #expect(snap.instances[0].data?.arr?.health == ["Indexers unavailable due to failures: Example"])
        #expect(snap.instances[1].data?.arr?.health == [])
    }

    @Test func sonarrAddressRejectedAsRadarr() async {
        let t = FakeTransport()
        t.on("/api/v3/system/status", fixture: "sonarr-status.json")
        guard case .failure(let message) = await Engine(transport: t).test(movies, secret: "k") else { Issue.record("expected failure"); return }
        #expect(message.contains("Sonarr"))
    }
}
