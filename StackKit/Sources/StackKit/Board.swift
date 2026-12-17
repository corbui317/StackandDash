import Foundation

/// The home screen as data: a section per server, a row per stack, a tile per container. Pure, built from the snapshot.
public struct Board: Equatable, Sendable {
    public var sections: [ServerSection]

    public struct ServerSection: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var host: String?
        public var online: Bool
        public var stacks: [StackRow]
        public var running: Int { stacks.reduce(0) { $0 + $1.running } }
        public var total: Int { stacks.reduce(0) { $0 + $1.total } }
    }

    public struct StackRow: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var tiles: [Tile]
        public var running: Int { tiles.filter(\.isRunning).count }
        public var total: Int { tiles.count }
    }

    public struct Tile: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var image: String
        public var status: String
        public var isRunning: Bool
        public var monogram: String
    }

    static let ungrouped = "Ungrouped"
}

extension Snapshot {
    /// nil when no topology source is configured.
    public var board: Board? {
        guard let topology else { return nil }
        func order(_ a: String, _ b: String) -> Bool { a.localizedCaseInsensitiveCompare(b) == .orderedAscending }

        var servers = topology.servers.map { ($0.id, $0.name, $0.host, $0.online) }
        // A container on a server the source didn't list still deserves a place on the board.
        for c in topology.containers where !servers.contains(where: { $0.0 == c.serverID }) {
            servers.append((c.serverID, c.serverID.split(separator: "/").last.map(String.init) ?? c.serverID, nil, true))
        }
        let sections = servers.map { id, name, host, online in
            let byStack = Dictionary(grouping: topology.containers.filter { $0.serverID == id }, by: { $0.stack ?? Board.ungrouped })
            let stacks = byStack.keys.sorted { a, b in
                if a == Board.ungrouped || b == Board.ungrouped { return b == Board.ungrouped && a != Board.ungrouped }
                return order(a, b)
            }.map { stack in
                Board.StackRow(id: "\(id)/\(stack)", name: stack, tiles: byStack[stack]!.sorted { order($0.name, $1.name) }.map(Board.Tile.init))
            }
            return Board.ServerSection(id: id, name: name, host: host, online: online, stacks: stacks)
        }
        return Board(sections: sections.sorted { order($0.name, $1.name) })
    }
}

extension Board.Tile {
    init(_ c: TopologyData.Container) {
        self.init(id: c.id, name: c.name, image: c.image, status: c.status.isEmpty ? c.state : c.status,
                  isRunning: c.isRunning, monogram: Self.monogram(c.name))
    }

    /// Up to two capitals: "plex" -> "P", "radarr-4k" -> "R4".
    static func monogram(_ name: String) -> String {
        let words = name.split { !$0.isLetter && !$0.isNumber }
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }
}
