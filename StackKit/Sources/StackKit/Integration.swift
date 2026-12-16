import Foundation

protocol Integration: Sendable {
    func headers(secret: String) -> [String: String]
    func fetch(_ client: Client, now: Date) async throws -> IntegrationData
    func test(_ client: Client) async throws
}

func integration(_ kind: AppKind) -> any Integration {
    switch kind {
    case .radarr, .sonarr: Arr()
    }
}
