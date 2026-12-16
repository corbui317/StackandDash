import Foundation

public struct SeerrData: Codable, Equatable, Sendable {
    public var pending: [MediaRequest]
    public var recent: [MediaRequest]
}

public struct MediaRequest: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var requestedBy: String
    public var state: String
    /// "movie/123" or "tv/456": the title lookup key.
    var media: String
    var titleResolved: Bool
}

/// Overseerr, Jellyseerr and Seerr share this API.
struct Seerr: Integration {
    struct Page: Decodable {
        struct Request: Decodable {
            struct Media: Decodable { var tmdbId: Int }
            struct User: Decodable { var displayName: String? }
            var id: Int
            var status: Int
            var type: String
            var media: Media
            var requestedBy: User?
        }
        var results: [Request]
    }
    struct Details: Decodable { var title: String?; var name: String? }

    func headers(secret: String) -> [String: String] { ["X-Api-Key": secret] }

    func test(_ client: Client) async throws {
        _ = try await client.get(Page.self, "api/v1/request", query: ["take": "1"])
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        async let pendingPage = client.get(Page.self, "api/v1/request", query: ["take": "50", "filter": "pending", "sort": "added"])
        async let recentPage = client.get(Page.self, "api/v1/request", query: ["take": "20", "sort": "added"])
        let (pending, recent) = try await (pendingPage.results, recentPage.results)

        var titles: [String: String] = [:]
        for r in (previous?.seerr).map({ $0.pending + $0.recent }) ?? [] where r.titleResolved { titles[r.media] = r.title }
        let unknown = Set((pending + recent).map { "\($0.type)/\($0.media.tmdbId)" }).subtracting(titles.keys)
        await withTaskGroup(of: (String, String?).self) { group in
            for key in unknown {
                group.addTask {
                    let details = try? await client.get(Details.self, "api/v1/\(key)")
                    return (key, details?.title ?? details?.name)
                }
            }
            for await (key, title) in group { titles[key] = title }
        }

        func convert(_ r: Page.Request) -> MediaRequest {
            let key = "\(r.type)/\(r.media.tmdbId)"
            let state = switch r.status {
            case 1: "Pending"
            case 2: "Approved"
            case 3: "Declined"
            case 4: "Failed"
            case 5: "Completed"
            default: "Unknown"
            }
            return MediaRequest(
                id: r.id, title: titles[key] ?? "\(r.type == "tv" ? "Series" : "Movie") \(r.media.tmdbId)",
                requestedBy: r.requestedBy?.displayName ?? "Someone", state: state, media: key, titleResolved: titles[key] != nil)
        }
        return IntegrationData(seerr: SeerrData(pending: pending.map(convert), recent: recent.map(convert)))
    }

    func perform(_ action: Action, _ client: Client) async throws {
        switch action {
        case .approveRequest(let id):
            _ = try await client.data("api/v1/request/\(id)/approve", method: "POST")
        case .declineRequest(let id):
            _ = try await client.data("api/v1/request/\(id)/decline", method: "POST")
        default:
            throw APIError.message("Seerr does not support this action.")
        }
    }
}
