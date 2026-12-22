import Foundation

public struct ArrData: Codable, Equatable, Sendable {
    public var queue: [QueueItem]
    public var calendar: [CalendarItem]
    public var missing: [MissingItem]
    public var health: [String]
}

public struct QueueItem: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var subtitle: String
    public var state: String
    public var progress: Double
    public var timeLeft: String?
    public var warning: Bool
    public var failed: Bool
}

public struct CalendarItem: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var subtitle: String
    public var date: Date
    /// A release day rather than an air time, stored as midnight UTC. Nil in older saves.
    public var allDay: Bool?

    /// Start of the day it falls on. A release day keeps its date in every time zone.
    public func day(in calendar: Calendar = .current) -> Date {
        guard allDay == true else { return calendar.startOfDay(for: date) }
        return calendar.date(from: calendar.inUTC.dateComponents([.era, .year, .month, .day], from: date))!
    }
}

extension Calendar {
    var inUTC: Calendar {
        var utc = self
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        return utc
    }

    /// Midnight UTC of the user's current day: how Radarr writes "today".
    func releaseDay(of now: Date) -> Date {
        inUTC.date(from: dateComponents([.era, .year, .month, .day], from: now))!
    }
}

public struct MissingItem: Codable, Equatable, Identifiable, Sendable {
    /// Movie id (Radarr) or episode id (Sonarr).
    public var id: Int
    public var title: String
    public var subtitle: String
}

/// An item from a merged list, tagged with the instance it came from.
public struct Tagged<Item: Sendable & Identifiable>: Identifiable, Sendable where Item.ID: Sendable {
    public var instance: InstanceSnapshot
    public var item: Item
    public var id: String { "\(instance.id)-\(item.id)" }
}

extension Snapshot {
    public func queue(only id: UUID? = nil) -> [Tagged<QueueItem>] {
        merged(only: id) { $0.queue }
    }

    /// By day, release days first. Past release days are left out: a saved snapshot can outlive them.
    public func calendar(only id: UUID? = nil, now: Date = Date(), in calendar: Calendar = .current) -> [Tagged<CalendarItem>] {
        let today = calendar.startOfDay(for: now)
        func key(_ item: CalendarItem) -> (Date, Int, Date) { (item.day(in: calendar), item.allDay == true ? 0 : 1, item.date) }
        return merged(only: id) { $0.calendar }
            .filter { $0.item.allDay != true || $0.item.day(in: calendar) >= today }
            .sorted { key($0.item) < key($1.item) }
    }

    private func merged<T>(only id: UUID?, _ items: (ArrData) -> [T]) -> [Tagged<T>] {
        instances
            .filter { id == nil || $0.id == id }
            .flatMap { instance in (instance.data?.arr).map(items)?.map { Tagged(instance: instance, item: $0) } ?? [] }
    }
}

/// Radarr and Sonarr share the v3 API.
struct Arr: Integration {
    struct Status: Decodable { var appName: String }
    struct Page<T: Decodable>: Decodable { var records: [T] }
    struct Series: Decodable { var title: String }
    struct Episode: Decodable {
        var id: Int?
        var seasonNumber: Int
        var episodeNumber: Int
        var title: String?
        var airDateUtc: String?
        var series: Series?
        var label: String {
            let code = String(format: "S%02dE%02d", seasonNumber, episodeNumber)
            return title.map { "\(code) · \($0)" } ?? code
        }
    }
    struct Movie: Decodable {
        var id: Int?
        var title: String
        var year: Int?
        var inCinemas: String?
        var digitalRelease: String?
        var physicalRelease: String?
    }
    struct Queue: Decodable {
        var id: Int
        var title: String?
        var status: String?
        var size: Double?
        var sizeleft: Double?
        var timeleft: String?
        var trackedDownloadStatus: String?
        var trackedDownloadState: String?
        var movie: Movie?
        var series: Series?
        var episode: Episode?
    }
    struct Health: Decodable { var message: String }

    func headers(secret: String) -> [String: String] { ["X-Api-Key": secret] }

    func test(_ client: Client) async throws {
        let status = try await client.get(Status.self, "api/v3/system/status")
        guard status.appName.lowercased() == client.instance.kind.rawValue else {
            throw APIError.message("This address is running \(status.appName), not \(client.instance.kind.displayName).")
        }
    }

    func perform(_ action: Action, _ client: Client) async throws {
        switch action {
        case .searchMissing(let id):
            let sonarr = client.instance.kind == .sonarr
            let command: [String: Any] = sonarr ? ["name": "EpisodeSearch", "episodeIds": [id]] : ["name": "MoviesSearch", "movieIds": [id]]
            _ = try await client.data("api/v3/command", method: "POST", body: JSONSerialization.data(withJSONObject: command))
        case .removeQueueItem(let id):
            _ = try await client.data("api/v3/queue/\(id)", query: ["removeFromClient": "true", "blocklist": "false"], method: "DELETE")
        default:
            throw APIError.message("\(client.instance.kind.displayName) does not support this action.")
        }
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        let sonarr = client.instance.kind == .sonarr
        let include = sonarr ? ["includeSeries": "true", "includeEpisode": "true"] : ["includeMovie": "true"]
        let iso = ISO8601DateFormatter()
        // Releases are whole days, so today's still counts after its midnight has passed.
        let today = Calendar.current.releaseDay(of: now)
        let range = ["start": iso.string(from: sonarr ? now : today), "end": iso.string(from: now + 30 * 86400)]

        async let queue = client.get(Page<Queue>.self, "api/v3/queue", query: include.merging(["pageSize": "200"]) { a, _ in a })
        async let health = client.get([Health].self, "api/v3/health")
        let calendar: [CalendarItem]
        let missing: [MissingItem]
        let page = ["pageSize": "50", "monitored": "true"]
        if sonarr {
            async let episodes = client.get([Episode].self, "api/v3/calendar", query: range.merging(["includeSeries": "true"]) { a, _ in a })
            async let wanted = client.get(Page<Episode>.self, "api/v3/wanted/missing", query: page.merging(["includeSeries": "true"]) { a, _ in a })
            calendar = try await episodes.compactMap { e in
                guard let id = e.id, let date = e.airDateUtc.flatMap(iso.date(from:)) else { return nil }
                return CalendarItem(id: id, title: e.series?.title ?? "Unknown", subtitle: e.label, date: date)
            }
            missing = try await wanted.records.compactMap { e in
                e.id.map { MissingItem(id: $0, title: e.series?.title ?? "Unknown", subtitle: e.label) }
            }
        } else {
            async let movies = client.get([Movie].self, "api/v3/calendar", query: range)
            async let wanted = client.get(Page<Movie>.self, "api/v3/wanted/missing", query: page)
            calendar = try await movies.compactMap { m in
                let releases = [("Digital release", m.digitalRelease), ("Physical release", m.physicalRelease), ("In cinemas", m.inCinemas)]
                    .compactMap { label, raw in raw.flatMap(iso.date(from:)).map { (label: label, date: $0) } }
                    .filter { $0.date >= today }
                guard let id = m.id, let next = releases.min(by: { $0.date < $1.date }) else { return nil }
                return CalendarItem(id: id, title: m.title, subtitle: next.label, date: next.date, allDay: true)
            }
            missing = try await wanted.records.compactMap { m in
                m.id.map { MissingItem(id: $0, title: m.title, subtitle: m.year.map(String.init) ?? "") }
            }
        }

        return try await IntegrationData(arr: ArrData(
            queue: queue.records.map { r in
                let size = r.size ?? 0
                return QueueItem(
                    id: r.id, title: r.movie?.title ?? r.series?.title ?? r.title ?? "Unknown",
                    subtitle: r.episode?.label ?? r.title ?? "",
                    state: r.trackedDownloadState ?? r.status ?? "unknown",
                    progress: size > 0 ? 1 - (r.sizeleft ?? 0) / size : 0,
                    timeLeft: r.timeleft, warning: (r.trackedDownloadStatus ?? "ok") != "ok",
                    failed: r.status == "failed" || r.trackedDownloadStatus == "error" || ["failed", "failedPending"].contains(r.trackedDownloadState))
            },
            calendar: calendar, missing: missing, health: health.map(\.message)))
    }
}
