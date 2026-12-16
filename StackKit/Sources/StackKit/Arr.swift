import Foundation

public struct ArrData: Codable, Equatable, Sendable {
    public var queue: [QueueItem]
}

public struct QueueItem: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var subtitle: String
    public var state: String
    public var progress: Double
    public var timeLeft: String?
    public var warning: Bool
}

/// Radarr and Sonarr share the v3 API.
struct Arr: Integration {
    struct Status: Decodable { var appName: String }
    struct Page<T: Decodable>: Decodable { var records: [T] }
    struct Media: Decodable { var title: String }
    struct Queue: Decodable {
        var id: Int
        var title: String?
        var status: String?
        var size: Double?
        var sizeleft: Double?
        var timeleft: String?
        var trackedDownloadStatus: String?
        var trackedDownloadState: String?
        var movie: Media?
    }

    func headers(secret: String) -> [String: String] { ["X-Api-Key": secret] }

    func test(_ client: Client) async throws {
        let status = try await client.get(Status.self, "api/v3/system/status")
        guard status.appName.lowercased() == client.instance.kind.rawValue else {
            throw APIError.message("This address is running \(status.appName), not \(client.instance.kind.displayName).")
        }
    }

    func fetch(_ client: Client, now: Date) async throws -> IntegrationData {
        let queue = try await client.get(Page<Queue>.self, "api/v3/queue", query: ["pageSize": "200", "includeMovie": "true"])
        return IntegrationData(arr: ArrData(queue: queue.records.map { r in
            let size = r.size ?? 0
            return QueueItem(
                id: r.id, title: r.movie?.title ?? r.title ?? "Unknown", subtitle: r.title ?? "",
                state: r.trackedDownloadState ?? r.status ?? "unknown",
                progress: size > 0 ? 1 - (r.sizeleft ?? 0) / size : 0,
                timeLeft: r.timeleft, warning: (r.trackedDownloadStatus ?? "ok") != "ok")
        }))
    }
}
