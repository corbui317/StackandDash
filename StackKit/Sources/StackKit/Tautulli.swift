import Foundation

public struct TautulliData: Codable, Equatable, Sendable {
    public var history: [Play]
    public var totalPlays: Int
    public var totalDuration: String
    public var topUsers: [Top]
    public var topMovies: [Top]
    public var topShows: [Top]

    public struct Play: Codable, Equatable, Identifiable, Sendable {
        public var id: Int
        public var user: String
        public var title: String
        public var date: Date
    }
    public struct Top: Codable, Equatable, Identifiable, Sendable {
        public var name: String
        public var plays: Int
        public var id: String { name }
    }
}

struct Tautulli: Integration {
    struct Envelope<T: Decodable>: Decodable {
        struct Response: Decodable { var data: T }
        var response: Response
    }
    struct Outcome: Decodable {
        struct Response: Decodable { var result: String; var message: String? }
        var response: Response
    }
    struct History: Decodable {
        struct Row: Decodable {
            var row_id: Int?
            var friendly_name: String?
            var full_title: String?
            var date: Double?
        }
        var recordsFiltered: Int
        var total_duration: String?
        var data: [Row]
    }
    struct Stat: Decodable {
        struct Row: Decodable {
            var title: String?
            var friendly_name: String?
            var total_plays: Int?
        }
        var stat_id: String
        var rows: [Row]
    }

    func headers(secret: String) -> [String: String] { [:] }

    // Tautulli only accepts its key as a query parameter, and reports errors inside a 200.
    func call<T: Decodable>(_ type: T.Type, _ client: Client, _ cmd: String, _ extra: [String: String]) async throws -> T {
        let data = try await client.data("api/v2", query: extra.merging(["apikey": client.secret, "cmd": cmd]) { a, _ in a })
        let outcome = try client.decode(Outcome.self, from: data, path: cmd).response
        guard outcome.result == "success" else {
            let message = outcome.message ?? "Tautulli reported an error."
            throw message.lowercased().contains("apikey") ? APIError.auth(401) : APIError.message(message)
        }
        return try client.decode(Envelope<T>.self, from: data, path: cmd).response.data
    }

    func test(_ client: Client) async throws {
        _ = try await call(History.self, client, "get_history", ["length": "1"])
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        async let historyCall = call(History.self, client, "get_history", ["length": "25"])
        async let statsCall = call([Stat].self, client, "get_home_stats", ["stats_count": "5"])
        let (history, stats) = try await (historyCall, statsCall)
        func top(_ id: String) -> [TautulliData.Top] {
            (stats.first { $0.stat_id == id }?.rows ?? []).compactMap { row in
                (id == "top_users" ? row.friendly_name : row.title).map { .init(name: $0, plays: row.total_plays ?? 0) }
            }
        }
        return IntegrationData(tautulli: TautulliData(
            history: history.data.enumerated().map { index, row in
                .init(id: row.row_id ?? -index - 1, user: row.friendly_name ?? "Unknown", title: row.full_title ?? "Unknown", date: Date(timeIntervalSince1970: row.date ?? 0))
            },
            totalPlays: history.recordsFiltered, totalDuration: history.total_duration ?? "",
            topUsers: top("top_users"), topMovies: top("top_movies"), topShows: top("top_tv")))
    }
}
