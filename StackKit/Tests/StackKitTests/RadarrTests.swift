import Foundation
import Testing
@testable import StackKit

struct RadarrTests {
    @Test func queueAppearsInSnapshot() async {
        let t = radarrTransport()
        let i = radarr()
        let snap = await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot
        let s = snap.instances[0]
        #expect(s.status == .ok)
        #expect(s.data?.arr?.queue.map(\.title) == ["Sintel", "Tears of Steel"])
        #expect(s.data?.arr?.queue[0].progress == 0.75)
        #expect(t.requests.allSatisfy { $0.value(forHTTPHeaderField: "X-Api-Key") == "k" })
    }

    @Test func authFailure() async {
        let t = FakeTransport()
        t.on("/api/v3", status: 401, json: "{}")
        let i = radarr()
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "bad"]).snapshot.instances[0]
        #expect(s.status == .authFailed)
        #expect(s.error?.contains("401") == true)
    }

    @Test func unreachable() async {
        let t = FakeTransport()
        t.fail(.cannotConnectToHost)
        let i = radarr()
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot.instances[0]
        #expect(s.status == .unreachable)
        #expect(s.error != nil)
    }

    @Test func malformed() async {
        let t = radarrTransport()
        t.on("/api/v3/queue", json: "<html>nope</html>")
        let i = radarr()
        let s = await Engine(transport: t).refresh([i], secrets: [i.id: "k"]).snapshot.instances[0]
        #expect(s.status == .unreachable)
        #expect(s.error?.contains("Unexpected response") == true)
    }

    @Test func testConnection() async {
        let i = radarr()
        #expect(await Engine(transport: radarrTransport()).test(i, secret: "k") == .success)
        let t = FakeTransport()
        t.on("/api/v3/system/status", status: 401, json: "{}")
        guard case .failure(let message) = await Engine(transport: t).test(i, secret: "bad") else { Issue.record("expected failure"); return }
        #expect(message.contains("401"))
    }
}

struct ReleaseDayTests {
    /// Noon UTC on the day of the fixture's digital release (13 January 1970).
    let noon = Date(timeIntervalSince1970: 12 * 86400 + 43200)

    @Test func movieReleasedTodayIsStillListedLaterThatDay() async {
        let t = radarrTransport()
        t.on("/api/v3/calendar", fixture: "radarr-calendar.json")
        let now = noon
        let snap = await Engine(transport: t, now: { now }).refresh([radarr()], secrets: [:]).snapshot
        #expect(snap.instances[0].data?.arr?.calendar.map(\.subtitle) == ["Digital release"])
        #expect(t.requests.contains { $0.url!.query?.contains("start=1970-01-13T00") == true })
    }

    func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    func release(_ day: Int, id: Int = 1) -> CalendarItem {
        CalendarItem(id: id, title: "Movie", subtitle: "Digital release", date: Date(timeIntervalSince1970: Double(day) * 86400), allDay: true)
    }

    @Test(arguments: ["America/Los_Angeles", "UTC", "Pacific/Auckland"])
    func releaseKeepsItsDateInEveryZone(zone: String) {
        let local = calendar(zone)
        let shown = local.dateComponents([.year, .month, .day], from: release(12).day(in: local))
        #expect([shown.year, shown.month, shown.day] == [1970, 1, 13])
    }

    @Test(arguments: ["America/Los_Angeles", "Pacific/Auckland"])
    func savedReleaseStaysUntilItsLocalDayEnds(zone: String) {
        let local = calendar(zone)
        let snapshot = snapshot([release(12)])
        func at(_ day: Int, _ hour: Int) -> Date {
            local.date(from: DateComponents(year: 1970, month: 1, day: day, hour: hour))!
        }
        #expect(snapshot.calendar(now: at(13, 23), in: local).count == 1)
        #expect(snapshot.calendar(now: at(14, 1), in: local).isEmpty)
    }

    @Test func releaseSortsBeforeThatLocalDaysEpisodes() {
        let local = calendar("America/Los_Angeles")
        // 18:00 on 12 January and 01:00 on 13 January in Los Angeles.
        let evening = CalendarItem(id: 2, title: "Before", subtitle: "", date: Date(timeIntervalSince1970: 12 * 86400 + 2 * 3600))
        let night = CalendarItem(id: 3, title: "After", subtitle: "", date: Date(timeIntervalSince1970: 12 * 86400 + 9 * 3600))
        let items = snapshot([night, release(12), evening]).calendar(now: evening.date, in: local)
        #expect(items.map(\.item.id) == [2, 1, 3])
    }

    func snapshot(_ items: [CalendarItem]) -> Snapshot {
        var instance = InstanceSnapshot(id: UUID(), name: "Radarr", kind: .radarr, status: .ok)
        instance.data = IntegrationData(arr: ArrData(queue: [], calendar: items, missing: [], health: []))
        return Snapshot(instances: [instance])
    }

    @Test func calendarItemSavedByThePreviousVersionStillLoads() throws {
        let saved = Data(#"{"id":12,"title":"Big Buck Bunny","subtitle":"Digital release","date":0}"#.utf8)
        #expect(try JSONDecoder().decode(CalendarItem.self, from: saved).allDay == nil)
    }
}
