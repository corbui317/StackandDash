import Foundation

/// What a topology source (Komodo, later Portainer or Docker) reports about the machines and containers it manages.
public struct TopologyData: Codable, Equatable, Sendable {
    public var servers: [Server]
    public var containers: [Container]

    public init(servers: [Server] = [], containers: [Container] = []) {
        self.servers = servers
        self.containers = containers
    }

    public struct Server: Codable, Equatable, Identifiable, Sendable {
        /// Unique across sources: "<source instance>/<source's own id>".
        public var id: String
        public var source: UUID
        public var name: String
        /// Where this machine can be reached from here, when known.
        public var host: String?
        public var online: Bool
    }

    public struct Port: Codable, Equatable, Sendable {
        public var privatePort: Int
        public var publicPort: Int?
    }

    public struct Container: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var source: UUID
        /// The `Server.id` this container runs on.
        public var serverID: String
        public var name: String
        public var image: String
        public var state: String
        public var status: String
        /// Compose project name; nil when the container isn't part of one.
        public var stack: String?
        public var ports: [Port]
        public var isRunning: Bool { state == "running" }
    }
}

extension Snapshot {
    /// Servers and containers from the preferred source: Komodo, then Portainer, then plain Docker.
    /// All instances of that one kind are merged, so two Komodo cores show up as one board.
    public var topology: TopologyData? {
        for kind in AppKind.topologySources {
            // What a source last said is stale once it is down: its machines are not known to be up.
            let sources = instances.filter { $0.kind == kind }.compactMap { instance -> TopologyData? in
                guard var data = instance.data?.topology else { return nil }
                if instance.isDown { data.servers = data.servers.map { var s = $0; s.online = false; return s } }
                return data
            }
            if !sources.isEmpty {
                return TopologyData(servers: sources.flatMap(\.servers), containers: sources.flatMap(\.containers))
            }
        }
        return nil
    }

    /// Whether the sidebar has machines to list under Servers.
    public var hasServers: Bool { topology?.servers.isEmpty == false }
}

extension AppKind {
    /// In order of preference.
    static let topologySources: [AppKind] = [.komodo, .portainer, .docker]
}
