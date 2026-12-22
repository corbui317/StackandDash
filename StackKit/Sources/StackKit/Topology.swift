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
        /// Only Komodo reports this; nil from other sources and in older saved files.
        public var updateAvailable: Bool?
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

    /// Whether the sidebar has machines to list under Servers. Containers count: the board makes a section
    /// for their server even when the source couldn't list its servers.
    public var hasServers: Bool { topology.map { !$0.servers.isEmpty || !$0.containers.isEmpty } ?? false }
}

/// A row on the Containers page.
public struct ListedContainer: Identifiable, Sendable {
    public var container: TopologyData.Container
    /// Which machine it is on; nil when the source has only one.
    public var server: String?
    /// nil when the source can't restart it.
    public var restart: Action?
    public var id: String { container.id }
}

extension InstanceSnapshot {
    public var listedContainers: [ListedContainer] {
        guard let topology = data?.topology else { return [] }
        let names = topology.servers.count > 1 ? Dictionary(topology.servers.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }) : [:]
        return topology.containers.sorted { $0.name < $1.name }.map {
            ListedContainer(container: $0, server: names[$0.serverID], restart: restartAction(for: $0))
        }
    }

    /// Only Komodo restarts containers. It knows its server by its own id, without the source prefix.
    func restartAction(for c: TopologyData.Container) -> Action? {
        guard kind == .komodo else { return nil }
        let prefix = "\(id)/"
        let server = c.serverID.hasPrefix(prefix) ? String(c.serverID.dropFirst(prefix.count)) : c.serverID
        return .restartContainer(server: server, name: c.name)
    }
}

extension Snapshot {
    /// The instances whose containers the Containers page lists, all of them, not only the source the board prefers.
    public var containerSources: [InstanceSnapshot] { instances.filter { AppKind.topologySources.contains($0.kind) } }

    /// Sources that failed and have never answered, so there is nothing of theirs to lay out.
    public var unansweredSources: [InstanceSnapshot] { containerSources.filter { $0.data == nil && $0.error != nil } }
}

extension AppKind {
    /// Server managers that aren't apps as well: they get no card of their own on the board.
    static let cardless: [AppKind] = [.portainer, .docker]

    /// In order of preference.
    public static let topologySources: [AppKind] = [.komodo] + cardless
}
