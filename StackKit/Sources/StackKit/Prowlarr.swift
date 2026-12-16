import Foundation

public struct ProwlarrData: Codable, Equatable, Sendable {
    public var indexers: [Indexer]
    public var health: [String]

    public struct Indexer: Codable, Equatable, Identifiable, Sendable {
        public enum State: String, Codable, Sendable { case healthy, failing, disabled }
        public var id: Int
        public var name: String
        public var state: State
        public var lastFailure: Date?
    }
}

struct Prowlarr: Integration {
    struct Status: Decodable { var appName: String }
    struct Indexer: Decodable { var id: Int; var name: String; var enable: Bool? }
    struct IndexerStatus: Decodable { var indexerId: Int; var mostRecentFailure: String? }
    struct Health: Decodable { var message: String }

    func headers(secret: String) -> [String: String] { ["X-Api-Key": secret] }

    func test(_ client: Client) async throws {
        let status = try await client.get(Status.self, "api/v1/system/status")
        guard status.appName == "Prowlarr" else { throw APIError.message("This address is running \(status.appName), not Prowlarr.") }
    }

    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData {
        async let indexerCall = client.get([Indexer].self, "api/v1/indexer")
        async let statusCall = client.get([IndexerStatus].self, "api/v1/indexerstatus")
        async let healthCall = client.get([Health].self, "api/v1/health")
        let (indexers, statuses, health) = try await (indexerCall, statusCall, healthCall)
        let iso = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions.insert(.withFractionalSeconds)
        return IntegrationData(prowlarr: ProwlarrData(
            indexers: indexers.map { indexer in
                let failure = statuses.first { $0.indexerId == indexer.id }
                return .init(
                    id: indexer.id, name: indexer.name,
                    state: indexer.enable == false ? .disabled : failure == nil ? .healthy : .failing,
                    lastFailure: failure?.mostRecentFailure.flatMap { iso.date(from: $0) ?? fractional.date(from: $0) })
            },
            health: health.map(\.message)))
    }
}
