import Foundation

public enum DetectSource: String, CaseIterable, Identifiable, Sendable {
    case komodo = "Komodo"
    case docker = "Docker Engine API"
    case portainer = "Portainer"
    public var id: String { rawValue }

    public var kind: AppKind {
        switch self {
        case .komodo: .komodo
        case .docker: .docker
        case .portainer: .portainer
        }
    }

    /// The server that was looked in, as an app to add.
    public func server(at url: URL, secret: String, certPin: String?) -> DraftInstance {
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
    /// Reads the server the same way the board does, then offers the containers that are apps we know.
    public func detect(_ source: DetectSource, at url: URL, secret: String, certPin: String? = nil) async -> DetectResult {
        var manager = Instance(name: source.rawValue, kind: source.kind, baseURL: url)
        manager.certPin = certPin
        let reader = integration(source.kind)
        let client = Client(instance: manager, secret: secret, transport: transport, headers: reader.headers(secret: secret))
        do {
            let topology: TopologyData
            if source == .komodo {
                topology = try await Komodo.topology(client)
            } else {
                topology = try await reader.fetch(client, now: Date(), previous: nil).topology ?? TopologyData()
            }
            // "Nothing found" would be a lie if no environment could be looked in.
            if source == .portainer, !topology.servers.isEmpty, !topology.servers.contains(where: \.online) {
                return .failure("Portainer couldn't read any of its environments. Check that they are online.")
            }
            let hosts = Dictionary(topology.servers.map { ($0.id, $0.host) }, uniquingKeysWith: { a, _ in a })
            // A container on a machine we can't place is skipped, and so is one known not to be running:
            // it would be saved and then reported as down.
            return .found(topology.containers.filter { $0.isRunning || $0.state == "unknown" || $0.state.isEmpty }.compactMap { c in
                (hosts[c.serverID] ?? nil).flatMap { Detector.draft(for: c, host: $0) }
            })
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

    /// Addresses that mean "the same machine as the manager" from the manager's point of view.
    static func host(of address: String?, manager: String?, sameMachine: Set<String>) -> String? {
        guard let address, !address.isEmpty,
              let parts = URLComponents(string: address.contains("://") ? address : "tcp://" + address)
        else { return nil }
        if parts.scheme == "unix" || parts.scheme == "npipe" { return manager }
        guard let host = parts.host, !host.isEmpty else { return nil }
        return sameMachine.union(["localhost", "127.0.0.1", "::1", "[::1]", "host.docker.internal"]).contains(host.lowercased()) ? manager : host
    }

    // Exact image names, so look-alikes (exporters, companion tools) don't match.
    static let known: [String: (kind: AppKind, port: Int)] = [
        "radarr": (.radarr, 7878), "sonarr": (.sonarr, 8989), "prowlarr": (.prowlarr, 9696),
        "plex": (.plex, 32400), "pms-docker": (.plex, 32400),
        "overseerr": (.seerr, 5055), "jellyseerr": (.seerr, 5055), "seerr": (.seerr, 5055),
        "tautulli": (.tautulli, 8181), "glances": (.glances, 61208), "komodo-core": (.komodo, 9120),
    ]

    /// An image's own name, without registry, path, tag or digest, lowercased.
    static func imageName(_ image: String) -> String {
        image.split(separator: "@").first?.split(separator: "/").last?.split(separator: ":").first?.lowercased() ?? ""
    }

    /// The supported app an image belongs to, and that app's usual port.
    static func match(image: String) -> (kind: AppKind, port: Int)? { known[imageName(image)] }

    /// The app to add for a container on the machine at `host`, or nil when it isn't one we support.
    static func draft(for container: TopologyData.Container, host: String) -> DraftInstance? {
        guard let match = match(image: container.image) else { return nil }
        let port = container.ports.first { $0.privatePort == match.port && $0.publicPort != nil }?.publicPort ?? match.port
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = host
        parts.port = port
        guard let url = parts.url else { return nil }
        var draft = DraftInstance(instance: Instance(name: container.name, kind: match.kind, baseURL: url), secret: "")
        draft.fromContainer = true
        return draft
    }
}
