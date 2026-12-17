import Foundation

protocol Integration: Sendable {
    func headers(secret: String) -> [String: String]
    func fetch(_ client: Client, now: Date, previous: IntegrationData?) async throws -> IntegrationData
    func test(_ client: Client) async throws
    func perform(_ action: Action, _ client: Client) async throws
}

extension Integration {
    func perform(_ action: Action, _ client: Client) async throws {
        throw APIError.message("\(client.instance.kind.displayName) does not support this action.")
    }
}

func integration(_ kind: AppKind) -> any Integration {
    switch kind {
    case .radarr, .sonarr: Arr()
    case .komodo: Komodo()
    case .plex: Plex()
    case .seerr: Seerr()
    case .glances: Glances()
    case .portainer: Portainer()
    case .docker: DockerEngine()
    case .prowlarr: Prowlarr()
    case .tautulli: Tautulli()
    }
}
