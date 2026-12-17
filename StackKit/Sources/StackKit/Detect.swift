import Foundation

public enum DetectSource: String, CaseIterable, Identifiable, Sendable {
    case komodo = "Komodo"
    case docker = "Docker Engine API"
    case portainer = "Portainer"
    public var id: String { rawValue }
}

public enum DetectResult: Equatable, Sendable {
    case found([DraftInstance])
    case untrustedCertificate(fingerprint: String)
    case failure(String)
}

extension Engine {
    public func detect(_ source: DetectSource, at url: URL, secret: String, certPin: String? = nil) async -> DetectResult {
        var manager = Instance(name: source.rawValue, kind: .komodo, baseURL: url)
        manager.certPin = certPin
        do {
            let containers = try await Detector.containers(source, manager, secret: secret, transport: transport)
            return .found(containers.compactMap { Detector.draft(for: $0, host: url.host ?? "") })
        } catch CertificateError.untrusted(let fingerprint) {
            return .untrustedCertificate(fingerprint: fingerprint)
        } catch {
            return .failure(Self.describe(error, secret: secret).1)
        }
    }
}

enum Detector {
    struct Port: Decodable { var PrivatePort: Int?; var PublicPort: Int? }
    struct Found { var name: String; var image: String; var ports: [Port] }
    struct DockerContainer: Decodable { var Image: String; var Names: [String]?; var Ports: [Port]? }
    struct KomodoContainer: Decodable { var name: String; var image: String?; var ports: [Port]? }
    struct Environment: Decodable { var Id: Int }

    static func containers(_ source: DetectSource, _ manager: Instance, secret: String, transport: any Transport) async throws -> [Found] {
        func docker(_ list: [DockerContainer]) -> [Found] {
            list.map { c in
                let name = c.Names?.first.map { String($0.drop { $0 == "/" }) } ?? c.Image
                return Found(name: name, image: c.Image, ports: c.Ports ?? [])
            }
        }
        var client = Client(instance: manager, secret: secret, transport: transport)
        switch source {
        case .docker:
            return docker(try await client.get([DockerContainer].self, "containers/json"))
        case .portainer:
            client.headers = ["X-API-Key": secret]
            var all: [Found] = []
            for env in try await client.get([Environment].self, "api/endpoints") {
                all += docker(try await client.get([DockerContainer].self, "api/endpoints/\(env.Id)/docker/containers/json"))
            }
            return all
        case .komodo:
            client.headers = Komodo().headers(secret: secret)
            let data = try await Komodo.call(client, "read", "ListAllDockerContainers")
            return try client.decode([KomodoContainer].self, from: data, path: "read")
                .sorted { $0.name < $1.name }
                .map { Found(name: $0.name, image: $0.image ?? "", ports: $0.ports ?? []) }
        }
    }

    // Exact image names, so look-alikes (exporters, companion tools) don't match.
    static let known: [String: (kind: AppKind, port: Int)] = [
        "radarr": (.radarr, 7878), "sonarr": (.sonarr, 8989), "prowlarr": (.prowlarr, 9696),
        "plex": (.plex, 32400), "pms-docker": (.plex, 32400),
        "overseerr": (.seerr, 5055), "jellyseerr": (.seerr, 5055), "seerr": (.seerr, 5055),
        "tautulli": (.tautulli, 8181), "glances": (.glances, 61208), "komodo-core": (.komodo, 9120),
    ]

    static func draft(for container: Found, host: String) -> DraftInstance? {
        let path = container.image.split(separator: "@")[safe: 0]?.split(separator: "/").last?.split(separator: ":").first
        guard let path, let match = known[path.lowercased()] else { return nil }
        let port = container.ports.first { $0.PrivatePort == match.port && $0.PublicPort != nil }?.PublicPort ?? match.port
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = host
        parts.port = port
        guard let url = parts.url else { return nil }
        return DraftInstance(instance: Instance(name: container.name, kind: match.kind, baseURL: url), secret: "")
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
