import Foundation

public struct PlexData: Codable, Equatable, Sendable {
    public var streams: [Stream]
    public var libraries: [Library]
    public var recentlyAdded: [Recent]

    public struct Stream: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var user: String
        public var title: String
        public var quality: String
        public var progress: Double
    }
    public struct Library: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var title: String
        public var type: String
    }
    public struct Recent: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var title: String
    }
}

struct Plex: Integration {
    struct Envelope<T: Decodable>: Decodable { var MediaContainer: T }
    struct Items: Decodable { var Metadata: [Item]? }
    struct Sections: Decodable {
        struct Directory: Decodable { var key: String; var title: String; var type: String? }
        var Directory: [Directory]?
    }
    struct Item: Decodable {
        struct User: Decodable { var title: String? }
        struct Session: Decodable { var id: String }
        struct Media: Decodable { var videoResolution: String? }
        struct Transcode: Decodable { var videoDecision: String? }
        var ratingKey: String?
        var title: String
        var parentTitle: String?
        var grandparentTitle: String?
        var viewOffset: Double?
        var duration: Double?
        var User: User?
        var Session: Session?
        var Media: [Media]?
        var TranscodeSession: Transcode?
    }

    func headers(secret: String) -> [String: String] { ["X-Plex-Token": secret] }

    func test(_ client: Client) async throws {
        _ = try await client.get(Envelope<Sections>.self, "library/sections")
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        async let sessions = client.get(Envelope<Items>.self, "status/sessions")
        async let sections = client.get(Envelope<Sections>.self, "library/sections")
        async let recent = client.get(Envelope<Items>.self, "library/recentlyAdded", query: ["X-Plex-Container-Start": "0", "X-Plex-Container-Size": "20"])
        return try await IntegrationData(plex: PlexData(
            streams: (sessions.MediaContainer.Metadata ?? []).compactMap { item in
                guard let id = item.Session?.id else { return nil }
                let resolution = item.Media?.first?.videoResolution.map { Int($0) == nil ? $0.uppercased() : "\($0)p" }
                let mode = item.TranscodeSession?.videoDecision == "transcode" ? "Transcoding" : "Direct"
                return .init(
                    id: id, user: item.User?.title ?? "Unknown",
                    title: [item.grandparentTitle, item.title].compactMap { $0 }.joined(separator: " · "),
                    quality: [resolution, mode].compactMap { $0 }.joined(separator: " · "),
                    progress: (item.duration ?? 0) > 0 ? (item.viewOffset ?? 0) / item.duration! : 0)
            },
            libraries: (sections.MediaContainer.Directory ?? []).map { .init(id: $0.key, title: $0.title, type: $0.type ?? "") },
            recentlyAdded: (recent.MediaContainer.Metadata ?? []).enumerated().map { index, item in
                .init(id: item.ratingKey ?? "\(index)", title: [item.grandparentTitle ?? item.parentTitle, item.title].compactMap { $0 }.joined(separator: " · "))
            }))
    }

    func perform(_ action: Action, _ client: Client) async throws {
        switch action {
        case .scanLibrary(let key):
            _ = try await client.data("library/sections/\(key)/refresh")
        case .stopStream(let id):
            _ = try await client.data("status/sessions/terminate", query: ["sessionId": id, "reason": "Stopped from StacknDash"])
        default:
            throw APIError.message("Plex does not support this action.")
        }
    }
}
