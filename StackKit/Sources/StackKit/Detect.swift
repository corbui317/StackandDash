import Foundation

public enum DetectSource: String, CaseIterable, Identifiable, Sendable {
    case komodo = "Komodo"
    case docker = "Docker Engine API"
    case portainer = "Portainer"
    public var id: String { rawValue }

    /// The server that was looked in, as an app to add.
    public func server(at url: URL, secret: String, certPin: String?) -> DraftInstance {
        let kind: AppKind = switch self {
        case .komodo: .komodo
        case .docker: .docker
        case .portainer: .portainer
        }
        var instance = Instance(name: kind.displayName, kind: kind, baseURL: url)
        instance.certPin = certPin
        return DraftInstance(instance: instance, secret: secret)
    }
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
            return .found(containers.compactMap { found in found.host.flatMap { Detector.draft(for: found, host: $0) } })
        } catch CertificateError.untrusted(let fingerprint) {
            return .untrustedCertificate(fingerprint: fingerprint)
        } catch {
            return .failure(Self.describe(error, secret: secret).1)
        }
    }
}

enum Detector {
    struct Port: Decodable {
        var PrivatePort: Int?
        var PublicPort: Int?
        private enum Keys: String, CodingKey { case PrivatePort, PublicPort, private_port, public_port }
        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            PrivatePort = try c.decodeIfPresent(Int.self, forKey: .PrivatePort) ?? c.decodeIfPresent(Int.self, forKey: .private_port)
            PublicPort = try c.decodeIfPresent(Int.self, forKey: .PublicPort) ?? c.decodeIfPresent(Int.self, forKey: .public_port)
        }
    }
    /// `host` is nil when we can't tell which machine the container runs on; such containers are skipped.
    struct Found { var name: String; var image: String; var ports: [Port]; var host: String? }
    struct DockerContainer: Decodable { var Image: String; var Names: [String]?; var Ports: [Port]? }
    struct KomodoContainer: Decodable { var server_id: String?; var name: String; var image: String?; var ports: [Port]? }
    struct KomodoServer: Decodable {
        struct Info: Decodable { var address: String? }
        var id: String
        var info: Info?
    }
    struct Environment: Decodable { var Id: Int; var URL: String?; var PublicURL: String? }

    /// Addresses that mean "the same machine as the manager" from the manager's point of view.
    static func host(of address: String?, manager: String?, sameMachine: Set<String>) -> String? {
        guard let address, !address.isEmpty,
              let parts = URLComponents(string: address.contains("://") ? address : "tcp://" + address)
        else { return nil }
        if parts.scheme == "unix" || parts.scheme == "npipe" { return manager }
        guard let host = parts.host, !host.isEmpty else { return nil }
        return sameMachine.union(["localhost", "127.0.0.1", "::1", "[::1]", "host.docker.internal"]).contains(host.lowercased()) ? manager : host
    }

    static func containers(_ source: DetectSource, _ manager: Instance, secret: String, transport: any Transport) async throws -> [Found] {
        let managerHost = manager.baseURL.host
        func docker(_ list: [DockerContainer], host: String?) -> [Found] {
            list.map { c in
                let name = c.Names?.first.map { String($0.drop { $0 == "/" }) } ?? c.Image
                return Found(name: name, image: c.Image, ports: c.Ports ?? [], host: host)
            }
        }
        var client = Client(instance: manager, secret: secret, transport: transport)
        switch source {
        case .docker:
            return docker(try await client.get([DockerContainer].self, "containers/json"), host: managerHost)
        case .portainer:
            client.headers = ["X-API-Key": secret]
            var all: [Found] = []
            for env in try await client.get([Environment].self, "api/endpoints") {
                // An environment that reports no address at all is Portainer's own local one.
                let address = [env.PublicURL, env.URL].compactMap { $0 }.first { !$0.isEmpty }
                let envHost = address == nil ? managerHost : host(of: address, manager: managerHost, sameMachine: [])
                all += docker(try await client.get([DockerContainer].self, "api/endpoints/\(env.Id)/docker/containers/json"), host: envHost)
            }
            return all
        case .komodo:
            client.headers = Komodo().headers(secret: secret)
            let servers = try client.decode([KomodoServer].self, from: try await Komodo.call(client, "read", "ListServers"), path: "read")
            // "periphery" is the service name in Komodo's own compose file: the agent next to Core.
            let hosts = Dictionary(servers.map { ($0.id, host(of: $0.info?.address, manager: managerHost, sameMachine: ["periphery"])) }, uniquingKeysWith: { a, _ in a })
            let data = try await Komodo.call(client, "read", "ListAllDockerContainers")
            return try client.decode([KomodoContainer].self, from: data, path: "read")
                .sorted { $0.name < $1.name }
                .map { c in Found(name: c.name, image: c.image ?? "", ports: c.ports ?? [], host: c.server_id.flatMap { hosts[$0] ?? nil }) }
        }
    }

    // Exact image names, so look-alikes (exporters, companion tools) don't match.
    static let known: [String: (kind: AppKind, port: Int)] = [
        "radarr": (.radarr, 7878), "sonarr": (.sonarr, 8989), "prowlarr": (.prowlarr, 9696),
        "plex": (.plex, 32400), "pms-docker": (.plex, 32400),
        "overseerr": (.seerr, 5055), "jellyseerr": (.seerr, 5055), "seerr": (.seerr, 5055),
        "tautulli": (.tautulli, 8181), "glances": (.glances, 61208), "komodo-core": (.komodo, 9120),
    ]

    /// The supported app an image belongs to, and that app's usual port.
    static func match(image: String) -> (kind: AppKind, port: Int)? {
        let name = image.split(separator: "@")[safe: 0]?.split(separator: "/").last?.split(separator: ":").first
        return name.flatMap { known[$0.lowercased()] }
    }

    static func draft(for container: Found, host: String) -> DraftInstance? {
        guard let match = match(image: container.image) else { return nil }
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
